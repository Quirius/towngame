extends SceneTree
## P8 crisis and world-pressure rules: pure, in memory, no storage. Run
## headless from game/.

const Crises := preload("res://domain/p8_crises.gd")
const Slot := preload("res://domain/p8_state.gd")
const P7Slot := preload("res://domain/p7_state.gd")
const Kind := preload("res://app/p8_run_kind.gd")
const P7Kind := preload("res://app/p7_run_kind.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P3Rules := preload("res://domain/p3_rules.gd")
const Town := preload("res://domain/p4_month_state.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const Replay := preload("res://app/p8_replay_diagnostic.gd")
const PREPARED := {"assign_food": 18, "assign_stone": 0, "assign_wood": 6}
## First bounded rolls 0..9999 of the fixed political stream (42, 54).
const POLITICAL_ROLLS := [1783, 3097, 5824, 9955, 6955, 1566]
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_pressure()
	_test_chance()
	_test_vulnerability()
	_test_severity_and_duration()
	_test_remaining_ranges()
	_test_modifier_validation()
	_test_neutral_identity()
	_test_yields()
	_test_epidemic_labor()
	_test_transition()
	_test_transition_chain()
	_test_no_direct_politics()
	_test_openings()
	_test_compound_routes()
	_test_forecast_draws_nothing()
	_test_seal_sequence()
	_test_replay()
	print("test_p8_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected,
		"%s (expected %s, got %s)" % [label, expected, actual])


func _canon(value: Variant) -> String:
	return JSON.stringify(value, "", true)


@warning_ignore("integer_division")
func _div(a: int, b: int) -> int:
	return a / b


func _test_pressure() -> void:
	var origin := Crises.PRESSURE_ORIGIN
	_eq(origin, 1250 * 12 + 2, "world pressure starts in March 1250")
	_eq([Crises.pressure(origin - 5), Crises.pressure(origin), Crises.pressure(origin + 1), Crises.pressure(origin + 72)],
		[0, 0, 1, 72], "pressure is the months elapsed since March 1250")
	var monotonic := true
	for index in range(origin - 24, origin + 2400):
		monotonic = monotonic and Crises.pressure(index + 1) >= Crises.pressure(index) and Crises.pressure(index + 1) <= Crises.pressure(index) + 1
	_check(monotonic, "pressure grows by exactly one a month after March 1250 and never falls")
	_eq(Crises.pressure(Climate.INDEX_MAX), Climate.INDEX_MAX - origin, "no artificial cap on pressure")
	_eq([Crises.level(0).id, Crises.level(11).id, Crises.level(12).id, Crises.level(36).id, Crises.level(72).id, Crises.level(108).id, Crises.level(5000).id],
		["low", "low", "rising", "high", "severe", "extreme", "extreme"], "broad pressure levels")


func _test_chance() -> void:
	var bases := []
	for p in [0, 1, 2, 12, 24, 48, 72, 96, 120]:
		bases.append(Crises.base_chance_bp(p))
	_eq(bases, [0, 0, 1, 36, 144, 576, 1296, 2304, 3600], "base chance pressure^2 / 4")
	_eq([Crises.chance_bp("epidemic", 0, "winter", 50), Crises.chance_bp("epidemic", 2, "spring", 0), Crises.chance_bp("drought", 2, "spring", 0)],
		[0, 1, 0], "near-zero chance at the start")
	_eq([Crises.chance_bp("drought", 72, "summer", 0), Crises.chance_bp("drought", 72, "summer", 25), Crises.chance_bp("drought", 72, "summer", 50)],
		[2592, 3240, 3888], "summer drought at pressure 72 with 0, 25 and 50 % vulnerability")
	_eq([Crises.chance_bp("storms", 72, "autumn", 0), Crises.chance_bp("epidemic", 72, "winter", 0), Crises.chance_bp("drought", 72, "winter", 0)],
		[1944, 1944, 324], "seasonal weights")
	_eq(Crises.chance_bp("drought", 200, "summer", 50), Crises.CHANCE_CAP_BP, "chance is bounded")
	var monotonic := true
	var positive := true
	var bounded := true
	for kind in Crises.KINDS:
		for season in ["spring", "summer", "autumn", "winter"]:
			for vulnerability in [0, 25, 50]:
				for p in 300:
					var chance := Crises.chance_bp(kind, p, season, vulnerability)
					monotonic = monotonic and Crises.chance_bp(kind, p + 1, season, vulnerability) >= chance
					bounded = bounded and chance >= 0 and chance <= Crises.CHANCE_CAP_BP
					if vulnerability < 50:
						monotonic = monotonic and Crises.chance_bp(kind, p, season, vulnerability + 25) >= chance
				positive = positive and Crises.chance_bp(kind, 72, season, 0) > 0
	_check(monotonic, "chance never falls with pressure or vulnerability")
	_check(bounded, "chance always 0..cap")
	_check(positive, "large stores never give immunity at high pressure")


func _test_vulnerability() -> void:
	var town := Town.make_fixture()
	var tiers := []
	for food in [11, 12, 35, 36, 1000]:
		town.stocks.food = food
		tiers.append(Crises.vulnerability_tier("drought", town))
	_eq(tiers, [2, 1, 1, 0, 0], "food reserve tiers (need 12 a month)")
	tiers = []
	for wood in [7, 8, 23, 24]:
		town.stocks.wood = wood
		tiers.append(Crises.vulnerability_tier("storms", town))
	_eq(tiers, [2, 1, 1, 0], "wood reserve tiers (a normal winter month needs 8)")
	_eq(Crises.vulnerability_tier("epidemic", town), 0, "no hardship, nobody without a home")
	town.hardship_streak = 1
	_eq(Crises.vulnerability_tier("epidemic", town), 1, "hardship makes an epidemic likelier")
	town.housing_units = 9
	_eq([Crises.vulnerability_tier("epidemic", town), Crises.vulnerability_pct("epidemic", town)], [2, 50], "crowding adds a second tier, at most 50 %")


func _test_severity_and_duration() -> void:
	_eq([Crises.severe_bp(0), Crises.severe_bp(24), Crises.severe_bp(150), Crises.severe_bp(200)], [0, 1440, 9000, 9000], "severe threshold")
	_eq([Crises.extreme_bp(36), Crises.extreme_bp(48), Crises.extreme_bp(72), Crises.extreme_bp(176), Crises.extreme_bp(300)],
		[0, 600, 1800, 7000, 7000], "extreme threshold")
	_eq([Crises.severity_for(72, 1799), Crises.severity_for(72, 1800), Crises.severity_for(72, 4319), Crises.severity_for(72, 4320), Crises.severity_for(0, 0)],
		["extreme", "severe", "severe", "moderate", "moderate"], "severity roll boundaries")
	_eq([Crises.duration_range("drought", 0), Crises.duration_range("drought", 35), Crises.duration_range("drought", 36),
		Crises.duration_range("drought", 107), Crises.duration_range("drought", 108), Crises.duration_range("drought", 1000)],
		[[3, 6], [3, 6], [3, 7], [3, 8], [3, 9], [3, 9]], "drought duration grows with pressure, by at most 3")
	_eq([Crises.duration_range("storms", 72), Crises.duration_range("epidemic", 71)], [[2, 6], [3, 6]], "fixture duration ranges")
	_eq([Crises.duration_for([3, 6], 0), Crises.duration_for([3, 6], 2499), Crises.duration_for([3, 6], 2500), Crises.duration_for([3, 6], 9999)],
		[3, 3, 4, 6], "duration roll boundaries")
	var inside := true
	for roll in range(0, 10000, 37):
		for span in [[3, 6], [2, 7], [3, 9]]:
			var months := Crises.duration_for(span, roll)
			inside = inside and months >= span[0] and months <= span[1]
	_check(inside, "every duration roll lies inside its range")


func _test_remaining_ranges() -> void:
	var honest := true
	var exact_only_last := true
	var shrinking := true
	for kind in Crises.KINDS:
		for p in [0, 36, 72, 108]:
			var span := Crises.duration_range(kind, p)
			var started: int = Crises.PRESSURE_ORIGIN + int(p)
			for duration in range(span[0], span[1] + 1):
				var crisis := {"duration": duration, "high": span[1], "kind": kind, "low": span[0], "severity": "moderate", "started": started}
				var previous: Array = [999, 999]
				for n in duration:
					var shown := Crises.remaining_range(crisis, started + n)
					var truth := Crises.remaining(crisis, started + n)
					honest = honest and shown[0] <= truth and truth <= shown[1] and shown[0] >= 1
					if shown[0] == shown[1]:
						exact_only_last = exact_only_last and shown[1] == 1 and truth == 1
					shrinking = shrinking and shown[1] < previous[1] and shown[0] <= previous[0]
					previous = shown
				_check(Crises.is_active_at(crisis, started + duration - 1) and not Crises.is_active_at(crisis, started + duration), "%s %d lasts exactly its duration" % [kind, duration])
	_check(honest, "the shown range always contains the true remaining months")
	_check(exact_only_last, "a single value is shown only when it ends after this month")
	_check(shrinking, "the range moves down every month")
	_eq(Crises.remaining_text(1, 1), "ends after this month", "last month text")
	_eq(Crises.remaining_text(2, 6), "about 2–6 more months, this one included", "range text")


func _test_modifier_validation() -> void:
	var neutral := {"absent_pct": 0, "food_crisis_pct": 100, "food_output_pct": 100, "heating_need_pct": 100, "wood_output_pct": 100}
	_check(Rules.validate_modifiers(neutral).is_empty(), "neutral crisis modifiers are valid")
	var extreme := {"absent_pct": 100, "food_crisis_pct": 1, "food_output_pct": 1000, "heating_need_pct": 0, "wood_output_pct": 1}
	_check(Rules.validate_modifiers(extreme).is_empty(), "extreme crisis modifiers are valid")
	for change in [["absent_pct", 101], ["absent_pct", -1], ["food_crisis_pct", 0], ["food_crisis_pct", 101], ["wood_output_pct", 0],
			["wood_output_pct", 101], ["food_output_pct", 0], ["absent_pct", 5.0], ["wood_output_pct", "75"]]:
		var bad := neutral.duplicate()
		bad[change[0]] = change[1]
		_check(not Rules.validate_modifiers(bad).is_empty(), "invalid crisis modifiers rejected %s" % [bad])
	var extra := neutral.duplicate()
	extra["x"] = 1
	_check(not Rules.validate_modifiers(extra).is_empty(), "an extra key is rejected")
	var missing := neutral.duplicate()
	missing.erase("absent_pct")
	_check(not Rules.validate_modifiers(missing).is_empty(), "a missing crisis key is rejected")
	_eq(Crises.modifiers({"food_output_pct": 125, "heating_need_pct": 0}, []),
		{"absent_pct": 0, "food_crisis_pct": 100, "food_output_pct": 125, "heating_need_pct": 0, "wood_output_pct": 100}, "no crisis is neutral")
	_eq(Crises.modifiers({"food_output_pct": 100, "heating_need_pct": 100}, Slot.COMPOUND_CRISES.duplicate(true)),
		{"absent_pct": 20, "food_crisis_pct": 65, "food_output_pct": 100, "heating_need_pct": 100, "wood_output_pct": 75}, "compound opening effects")


func _neutral(climate: Dictionary) -> Dictionary:
	return Crises.modifiers(climate, [])


func _test_neutral_identity() -> void:
	var town := Town.make_fixture()
	var errors: Array[String] = []
	var climates := [{"food_output_pct": 100, "heating_need_pct": 100}, {"food_output_pct": 40, "heating_need_pct": 300},
		{"food_output_pct": 150, "heating_need_pct": 0}, {"food_output_pct": 180, "heating_need_pct": 50}]
	for month in 36:
		var choices := P4Diagnostic.choices_for_month(town.month, town)
		var plan := Rules.plan_from_choices(choices, town.project_ids())
		var climate: Dictionary = climates[month % climates.size()]
		var seasonal := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors, climate)
		var crisis := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors, _neutral(climate))
		_check(not seasonal.is_empty(), "seasonal month %d" % town.month)
		_eq(Rules.record_text(crisis), Rules.record_text(seasonal), "neutral crisis modifiers equal the climate-only month %d" % town.month)
		var historical := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors)
		var neutral_p4 := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors, _neutral({"food_output_pct": 100, "heating_need_pct": 100}))
		_eq(Rules.record_text(neutral_p4), Rules.record_text(historical), "neutral crisis at 100 %% equals historical P4 month %d" % town.month)
		var plan_obj := preload("res://domain/p4_plan.gd").from_baseline(town, errors)
		plan_obj.apply_edits(choices, errors)
		town = preload("res://domain/p4_resolver.gd").resolve(town, plan_obj.freeze()).get_state()
	_check(errors.is_empty(), "identity prefix has no errors %s" % [errors])


func _record(town: Variant, modifiers: Dictionary, choices: Dictionary = {}) -> Dictionary:
	var values := Rules.baseline_choices(town.assignments, town.projects)
	for id in choices:
		values[id] = choices[id]
	var errors: Array[String] = []
	var record := Rules.simulate(town.to_opening(), town.fixture_inputs, Rules.plan_from_choices(values, town.project_ids()), errors, modifiers)
	_check(errors.is_empty() and not record.is_empty(), "simulation succeeds %s" % [errors])
	return record


func _test_yields() -> void:
	var town := Town.make_fixture()  # 8 food, 2 stone, 4 wood workers
	for season in Climate.FOOD_PCT:
		for severity in Climate.SEVERITIES:
			var climate := {"food_output_pct": Climate.FOOD_PCT[season][severity], "heating_need_pct": Climate.HEATING_PCT[season][severity]}
			for crisis_severity in Crises.SEVERITIES:
				var drought := Crises.effect_pct("drought", crisis_severity)
				var storms := Crises.effect_pct("storms", crisis_severity)
				var modifiers := _neutral(climate)
				modifiers.food_crisis_pct = drought
				modifiers.wood_output_pct = storms
				var record := _record(town, modifiers)
				var label := "%s %s, %s drought and storms" % [season, severity, crisis_severity]
				_eq(record.workforce.output.food, _div(_div(16 * climate.food_output_pct, 100) * drought, 100), label + ": food after the season, then the drought")
				_eq(record.workforce.output.wood, _div(8 * storms, 100), label + ": wood scaled by the storms")
				_eq(record.workforce.output.stone, 2, label + ": stone unchanged")
				_eq(record.workforce.assigned, town.assignments, label + ": same assignments")
				_eq(record.needs.food.required, 12, label + ": food need unchanged")
	var spring := _neutral({"food_output_pct": 100, "heating_need_pct": 100})
	spring.food_crisis_pct = 65
	_eq(_record(town, spring).workforce.output.food, 10, "16 food, severe drought: floor(10.4) = 10")
	var autumn := _neutral({"food_output_pct": 180, "heating_need_pct": 50})
	autumn.food_crisis_pct = 65
	_eq(_record(town, autumn).workforce.output.food, 18, "mild autumn 28, then severe drought floor(18.2) = 18")


func _test_epidemic_labor() -> void:
	var town := Town.make_fixture()  # 24 adults: food 8, stone 2, wood 4, 10 free
	var spring := _neutral({"food_output_pct": 100, "heating_need_pct": 100})
	spring.absent_pct = 20
	var record := _record(town, spring)
	var shares := Rules.absent_shares(record.opening, record.plan, Rules.absent_count(24, 20))
	_eq(Rules.absent_count(24, 20), 5, "20 % of 24 adults, rounded up")
	_eq(shares, {"food": 2, "stone": 0, "wood": 1, "idle": 2}, "largest remainder over food 8, stone 2, wood 4 and 10 free")
	_eq([record.workforce.output.food, record.workforce.output.stone, record.workforce.output.wood], [12, 2, 6], "working staff produce")
	_eq(record.workforce.assigned, {"food": 8, "stone": 2, "wood": 4}, "assignments are not changed by sickness")
	_eq([record.housing.workers_available, record.housing.built, record.workforce.housing_workers, record.workforce.idle], [8, 1, 3, 7],
		"sick free adults do not build homes; idle still counts them")
	_eq(record.next_workforce.assigned_after, {"food": 8, "stone": 2, "wood": 4}, "the assignments persist into next month")
	var ties := {"assignments": {"food": 4, "stone": 4, "wood": 4}, "commission": {"kind": "none", "workers": 0}, "projects": []}
	_eq(Rules.absent_shares({"population": {"adults": 12}}, ties, 2), {"food": 1, "stone": 1, "wood": 0, "idle": 0}, "equal remainders in the stable role order")
	_eq(Rules.absent_shares({"population": {"adults": 12}}, ties, 13), {}, "more absent than adults is out of range")
	# Every planned worker of a new project absent: the project waits, nothing is lost.
	var all_sick := _neutral({"food_output_pct": 100, "heating_need_pct": 100})
	all_sick.absent_pct = 100
	var stalled := _record(town, all_sick, {"commission_kind": "farm", "commission_priority": "normal", "commission_reserve": false, "commission_workers": 4})
	_eq([stalled.commission.status, stalled.commission.work_done, stalled.commission.workers], ["stalled", 0, 4], "a fully sick project stalls but keeps its workers")
	_check("\n".join(Rules.describe_warnings(stalled)).contains("all 4 of its workers are sick"), "the warning names the sickness")
	_eq([stalled.workforce.output.food, stalled.workforce.output.wood, stalled.housing.built], [0, 0, 0], "nobody works when everyone is sick")
	# Conservation over many months with projects, commissions and cancellations.
	var errors: Array[String] = []
	var conserved := true
	var bounded := true
	var persistent := true
	var replay := Town.make_fixture()
	replay.stocks = {"coin": 3000, "food": 3000, "stone": 3000, "wood": 3000}
	for month in 40:
		var choices := P4Diagnostic.choices_for_month(replay.month, replay)
		var plan := Rules.plan_from_choices(choices, replay.project_ids())
		var modifiers := _neutral({"food_output_pct": 100, "heating_need_pct": 100})
		modifiers.absent_pct = [10, 20, 30, 55][month % 4]
		var month_record := Rules.simulate(replay.to_opening(), replay.fixture_inputs, plan, errors, modifiers)
		if month_record.is_empty():
			break
		var adults: int = replay.population.adults
		var absent := Rules.absent_count(adults, modifiers.absent_pct)
		var split := Rules.absent_shares(month_record.opening, month_record.plan, absent)
		var total := 0
		var working := 0
		for role in split:
			total += split[role]
		for job in Rules.JOB_IDS:
			bounded = bounded and split[job] <= plan.assignments[job]
			working += plan.assignments[job] - split[job]
		for p in plan.projects:
			bounded = bounded and split[p.id] <= p.workers
			working += p.workers - split[p.id]
		if plan.commission.kind != "none":
			working += plan.commission.workers - split["commission"]
		working += month_record.housing.workers_available
		conserved = conserved and total == absent and working + absent == adults
		var wf: Dictionary = month_record.workforce
		conserved = conserved and wf.assigned_total + wf.project_workers + wf.housing_workers + wf.idle == adults
		conserved = conserved and wf.project_workers_working <= wf.project_workers - (absent - split.food - split.stone - split.wood - split.idle)
		persistent = persistent and month_record.workforce.assigned == plan.assignments
		var again := Rules.simulate(replay.to_opening(), replay.fixture_inputs, plan, errors, modifiers)
		_eq(Rules.record_text(again), Rules.record_text(month_record), "epidemic month %d is deterministic" % replay.month)
		var plan_obj := preload("res://domain/p4_plan.gd").from_baseline(replay, errors)
		plan_obj.apply_edits(choices, errors)
		replay = preload("res://domain/p4_resolver.gd").resolve(replay, plan_obj.freeze(), modifiers).get_state()
	_check(errors.is_empty(), "epidemic replay has no errors %s" % [errors])
	_check(conserved, "working plus absent labor is every adult, every month")
	_check(bounded, "no role loses more workers than it has")
	_check(persistent, "planned assignments are reported unchanged")


func _test_transition() -> void:
	var town := Town.make_fixture()
	var index := Crises.PRESSURE_ORIGIN + 206  # May 1267: the next month is June (summer)
	_eq([Climate.month_of_year(index), Climate.season_kind(Climate.season_index(index + 1))], [5, "summer"], "transition test month")
	var drought := {"duration": 5, "high": 9, "kind": "drought", "low": 3, "severity": "severe", "started": index - 1}
	var events := RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
	var probe := events.duplicate_rng()
	var turn := Crises.transition([drought], index, town, events, true)
	Crises.skip_generation(probe)
	_check(probe.equals(events), "one generation is exactly %d bounded calls" % Crises.GENERATION_CALLS)
	var entries: Array = turn.record.generation
	_eq([entries[0].kind, entries[0].reason, entries[0].spawned, entries[0].chance_bp], ["drought", "active", false, 0], "an active crisis is not started again")
	_eq([entries[1].reason, entries[2].reason], ["open", "open"], "other kinds may begin")
	_check(entries[1].chance_bp > 0 and entries[2].chance_bp > 0, "high pressure gives a real chance")
	_eq(entries[1].weight_pct, Crises.SEASON_WEIGHT.storms.summer, "the season of the next month weighs the chance")
	_eq(Crises.find_kind(turn.crises, "drought"), drought, "the continuing crisis is unchanged")
	var again := Crises.transition([drought], index, town, RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM), true)
	_eq(_canon(again), _canon(turn), "same inputs, same transition")
	# Ending: the crisis reached its duration, so it ends and cannot restart at once.
	var last := drought.duplicate()
	last.started = index - 4
	var ending := Crises.transition([last], index, town, RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM), true)
	_eq([ending.record.ended, ending.record.generation[0].reason, Crises.has_kind(ending.crises, "drought")], [["drought"], "ended", false], "an ended crisis does not restart in the same Seal")
	# Scenario rule: no new crisis may begin; the draws still happen.
	var closed_events := RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
	var closed := Crises.transition([], index, town, closed_events, false)
	var reasons := []
	for entry in closed.record.generation:
		reasons.append([entry.reason, entry.chance_bp, entry.spawned])
	_eq(reasons, [["scenario", 0, false], ["scenario", 0, false], ["scenario", 0, false]], "no new crisis in a closed scenario")
	_check(probe.equals(closed_events), "a closed scenario still draws one generation")
	_eq(closed.crises, [], "nothing begins")
	_eq(turn.record.index, index, "the record names the resolved month")
	_eq(turn.record.pressure_next, Crises.pressure(index + 1), "the record names the next pressure")


func _test_transition_chain() -> void:
	var town := Town.make_fixture()
	town.stocks.food = 5
	town.hardship_streak = 1
	var events := RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
	var active := []
	var index := Crises.PRESSURE_ORIGIN + 150
	var valid := true
	var distinct := true
	var honest := true
	var started := 0
	var overlap := 0
	for month in 360:
		var turn := Crises.transition(active, index, town, events, true)
		var season := Climate.season_kind(Climate.season_index(index + 1))
		for entry in turn.record.generation:
			honest = honest and entry.spawned == (entry.roll < entry.chance_bp)
			honest = honest and entry.weight_pct == Crises.SEASON_WEIGHT[entry.kind][season]
			honest = honest and entry.vulnerability_pct == Crises.vulnerability_pct(entry.kind, town)
			if entry.reason == Crises.REASON_OPEN:
				honest = honest and entry.chance_bp == Crises.chance_bp(entry.kind, Crises.pressure(index + 1), season, entry.vulnerability_pct)
			if entry.spawned:
				started += 1
				var crisis := Crises.find_kind(turn.crises, entry.kind)
				var span := Crises.duration_range(entry.kind, Crises.pressure(index + 1))
				honest = honest and crisis.started == index + 1 and crisis.low == span[0] and crisis.high == span[1] and crisis.duration == entry.duration
		active = turn.crises
		index += 1
		valid = valid and Crises.validate_active(active, index).is_empty() and active.size() <= Crises.MAX_ACTIVE
		var kinds := {}
		for crisis in active:
			distinct = distinct and not kinds.has(crisis.kind)
			kinds[crisis.kind] = true
		overlap += 1 if active.size() > 1 else 0
	_check(valid, "every generated opening is a valid set of active crises")
	_check(distinct, "never two crises of one kind")
	_check(honest, "every draw, chance, weight and new crisis follows the rules")
	_check(started > 10 and overlap > 10, "high pressure gives many and overlapping crises (%d started, %d overlap months)" % [started, overlap])


func _test_no_direct_politics() -> void:
	var town := Town.make_fixture()
	town.stocks = {"coin": 40, "food": 3000, "stone": 24, "wood": 3000}
	var calm := _record(town, _neutral({"food_output_pct": 100, "heating_need_pct": 100}))
	var all_crises := {"absent_pct": 30, "food_crisis_pct": 50, "food_output_pct": 100, "heating_need_pct": 100, "wood_output_pct": 40}
	var hard := _record(town, all_crises)
	var before := {"legitimacy": 60, "unrest": 10}
	var a := Politics.project(before, calm)
	var b := Politics.project(before, hard)
	_eq([b.unrest_after, b.legitimacy_after, b.risk_bp, b.base, b.target], [a.unrest_after, a.legitimacy_after, a.risk_bp, a.base, a.target],
		"crises without a shortage change neither Unrest nor Legitimacy")
	_check(hard.workforce.output.food < calm.workforce.output.food, "the crises really cut production")


func _test_openings() -> void:
	var normal := Slot.create("normal")
	var p7 := P7Slot.start("normal")
	_eq(normal.town.to_opening(), p7.town.to_opening(), "Normal is the P7 Normal town")
	_eq([normal.calendar, normal.political, normal.rng.to_dict()], [p7.calendar, p7.political, p7.rng.to_dict()], "Normal calendar, values and political stream are P7's")
	_eq([normal.crises, Crises.pressure(normal.month_index()), Climate.date_label(normal.climate())], [[], 0, "March 1250"], "Normal opens calm at pressure 0")
	_eq(normal.events.to_dict(), RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM).to_dict(), "fixed event stream")
	_check(not normal.events.equals(normal.rng), "event and political streams are separate")
	var compound := Slot.create("compound")
	_eq(Climate.date_label(compound.climate()), "March 1256", "Compound crisis opens in March 1256")
	_eq(Crises.pressure(compound.month_index()), 72, "72 months after March 1250")
	_eq([compound.political, compound.town.population, compound.town.housing_units],
		[{"legitimacy": 30, "unrest": 85}, {"adults": 24, "children": 18, "elderly": 14}, 14], "compound values, people and homes")
	_eq([compound.town.stocks, compound.town.assignments],
		[{"coin": 50, "food": 1, "stone": 20, "wood": 0}, {"food": 3, "stone": 17, "wood": 4}], "compound stores and jobs")
	_check(compound.town.validate().is_empty(), "compound town is a valid P4 opening")
	_check(Crises.validate_active(compound.crises, compound.month_index()).is_empty(), "compound crises are valid")
	var shown := []
	for view in Crises.views(compound.crises, compound.month_index()):
		shown.append([view.kind, view.severity, view.effect_pct, view.low, view.high])
	_eq(shown, [["drought", "severe", 65, 2, 6], ["storms", "moderate", 75, 2, 6], ["epidemic", "severe", 20, 2, 5]], "visible severity and remaining ranges")
	var truth := []
	for crisis in compound.crises:
		truth.append(Crises.remaining(crisis, compound.month_index()))
	_eq(truth, [3, 2, 2], "fixture: drought ends after May, storms and epidemic after April")
	_eq([Climate.view(compound.calendar, 3).severity, Climate.view(compound.calendar, 4).season], ["mild", "summer"], "precommitted mild May and summer")
	_eq([Slot.allows_new_crises("normal"), Slot.allows_new_crises("compound")], [true, false], "only the fixture forbids new crises")
	var view := Crises.outlook(compound.month_index(), compound.town, false)
	_eq([view.pressure, view.year, view.level, view.vulnerable], [72, 7, "severe", ["drought", "storms"]], "compound outlook")


## Seals slot with kind; returns [next slot, record].
func _seal(kind: Variant, slot: Variant, edits: Dictionary) -> Array:
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	if not edits.is_empty():
		_check(plan.apply_edits(edits, errors), "edits accepted %s" % [errors])
	var step: Variant = kind.resolve(slot, plan.freeze())
	_check(step.is_ok(), "month resolves %s" % [step.get_errors() if not step.is_ok() else []])
	return [step.get_state(), step.get_outcome().record]


func _effects_row(slot: Variant, record: Dictionary, job: String) -> Array:
	var effects := Crises.effects(record, Kind.month_modifiers(slot), slot.town.fixture_inputs)
	var entry: Dictionary = effects.jobs[job]
	return [entry.planned, entry.absent, entry.working, entry.actual, entry.uncut]


func _test_compound_routes() -> void:
	var kind := Kind.new("compound")
	var slot: Variant = kind.make_initial_state()
	var rows := []
	var stocks := []
	var ended := []
	for i in 6:
		var opening: Variant = slot
		var sealed := _seal(kind, slot, PREPARED if i == 0 else {})
		var record: Dictionary = sealed[1]
		slot = sealed[0]
		if i == 0:
			_eq([_effects_row(opening, record, "food"), _effects_row(opening, record, "wood"), _effects_row(opening, record, "stone")],
				[[18, 4, 14, 18, 28], [6, 1, 5, 7, 10], [0, 0, 0, 0, 0]], "prepared March: 5 sick, drought and storms")
		var month: Dictionary = slot.politics
		rows.append([month.unrest_after, month.legitimacy_after, month.risk_bp, month.roll, month.overthrown, slot.objective.met, slot.objective.status, slot.crises.size()])
		stocks.append([record.needs.food.unmet, record.needs.heating.unmet, record.migration.overcrowded_by, slot.town.stocks.food, slot.town.stocks.wood])
		ended.append(slot.crisis.ended)
	_eq(rows, [
		[79, 31, 0, 1783, false, 0, "active", 3],
		[73, 32, 0, 3097, false, 0, "active", 1],
		[67, 33, 0, 5824, false, 0, "active", 0],
		[61, 34, 0, 9955, false, 1, "active", 0],
		[55, 35, 0, 6955, false, 2, "active", 0],
		[49, 36, 0, 1566, false, 3, "complete", 0],
	], "prepared route: crises end after April and May, then three calm supplied months")
	_eq(stocks, [[0, 0, 0, 2, 1], [0, 0, 0, 3, 2], [0, 0, 0, 13, 11], [0, 0, 0, 41, 23], [0, 0, 0, 69, 35], [0, 0, 0, 97, 47]],
		"prepared months are fully supplied with exact stores")
	_eq(ended, [[], ["storms", "epidemic"], ["drought"], [], [], []], "the fixture crises end when documented")
	_eq(Climate.date_label(slot.climate()), "September 1256", "challenge completes at the opening of September 1256")
	_eq(slot.rng.get_draw_count(), 6, "six Seals, six political rolls")
	# Deliberately unchanged: short of food and heat under all three crises.
	var bad: Variant = kind.make_initial_state()
	var first := _seal(kind, bad, {})
	var march: Dictionary = first[1]
	_eq([march.needs.food.unmet, march.needs.food.required, march.needs.heating.unmet, march.needs.heating.required], [14, 17, 2, 6], "unchanged March shortages")
	_eq([_effects_row(bad, march, "food"), _effects_row(bad, march, "wood"), _effects_row(bad, march, "stone")],
		[[3, 1, 2, 2, 4], [4, 1, 3, 4, 6], [17, 3, 14, 14, 14]], "unchanged March: sick workers and crisis yields")
	bad = first[0]
	_eq([bad.politics.food_bp, bad.politics.heating_bp, bad.politics.base, bad.politics.target, bad.politics.unrest_after, bad.politics.legitimacy_after,
		bad.politics.risk_bp, bad.politics.roll, bad.politics.overthrown], [8235, 3333, 10568, 100, 95, 30, 775, 1783, false], "unchanged March survives a 7.75 % risk")
	var second := _seal(kind, bad, {})
	bad = second[0]
	_eq([second[1].needs.food.unmet, bad.politics.base, bad.politics.amplify_pct, bad.politics.unrest_after, bad.politics.legitimacy_after,
		bad.politics.risk_bp, bad.politics.roll, bad.politics.overthrown], [15, 11156, 115, 100, 26, 4025, 3097, true], "unchanged April is overthrown")
	_eq(bad.objective, {"met": 0, "status": "overthrown"}, "overthrow ends the attempt; no special crisis defeat")
	_eq(Climate.date_label(bad.climate()), "May 1256", "the attempt ends at the opening of May 1256")


func _test_forecast_draws_nothing() -> void:
	var kind := Kind.new("compound")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	var first := Kind.month_modifiers(slot)
	var record: Dictionary = kind.project(slot, plan.freeze()).get_record()
	for value in [6, 10, 14, 18]:
		plan.apply_edits({"assign_stone": 0, "assign_food": value, "assign_wood": 24 - value}, errors)
		var forecast: Variant = kind.project(slot, plan.freeze())
		Crises.effects(forecast.get_record(), Kind.month_modifiers(slot), slot.town.fixture_inputs)
		P7Kind.project_politics(slot, forecast)
		_eq(Kind.month_modifiers(slot), first, "the month's effects never depend on the plan (%d)" % value)
	plan.apply_edits({"assign_food": 3, "assign_stone": 17, "assign_wood": 4}, errors)
	_eq(Rules.record_text(kind.project(slot, plan.freeze()).get_record()), Rules.record_text(record), "same plan, same forecast")
	_eq([slot.rng.get_draw_count(), slot.events.get_draw_count()], [0, 0], "forecasts draw neither a political roll nor an event")


func _test_seal_sequence() -> void:
	var kind := Kind.new("normal")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	var forecast: Variant = kind.project(slot, plan.freeze())
	var step: Variant = kind.resolve(slot, plan.freeze())
	var next: Variant = step.get_state()
	_eq(Rules.record_text(step.get_outcome().record), Rules.record_text(forecast.get_record()), "the sealed month is the forecast month")
	var p7_kind := P7Kind.new("normal")
	var p7_slot: Variant = p7_kind.make_initial_state()
	var p7_step: Variant = p7_kind.resolve(p7_slot, p7_kind.open_plan(p7_slot, errors).freeze())
	_eq(Rules.record_text(step.get_outcome().record), Rules.record_text(p7_step.get_outcome().record), "a calm Normal March is exactly the P7 month")
	_eq([next.politics.unrest_after, next.politics.legitimacy_after, next.politics.risk_bp], [4, 61, 0], "Normal March: Unrest 4, Legitimacy 61, no risk")
	_eq(next.rng.get_draw_count(), 1, "one political roll per Seal")
	var probe: Variant = slot.events.duplicate_rng()
	Crises.skip_generation(probe)
	_check(probe.equals(next.events), "one generation per Seal")
	_eq(next.crisis.active, [], "the month was resolved with its own (no) crises")
	for entry in next.crisis.generation:
		_eq(entry.vulnerability_pct, Crises.vulnerability_pct(entry.kind, next.town), "vulnerability read after the month: " + entry.kind)
	_eq(next.crisis.pressure_next, 1, "April 1250 has pressure 1")
	_eq(next.crises, [], "pressure 1 starts nothing")
	_eq([slot.rng.get_draw_count(), slot.events.get_draw_count()], [0, 0], "the committed baseline keeps its streams")


func _test_replay() -> void:
	var result := Replay.run()
	_check(result.complete and result.agree, "repeated P8 replay complete and identical %s" % [result.errors])
	_eq(result.routes.prepared.status, "complete", "replay prepared route completes")
	_eq(result.routes.unchanged.status, "overthrown", "replay unchanged route is overthrown")
	_eq(result.routes.unchanged.counts.months, 2, "unchanged route ends at its second Seal")
	_check(result.routes.normal.counts.months > 0, "Normal months replayed")
	_check(result.routes.normal.counts.max_pressure > 0, "Normal pressure grows")
	print("P8 crisis replay SHA-256 ", result.sha256)
