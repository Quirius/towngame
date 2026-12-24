extends SceneTree
## P6 calendar, climate and seasonal rule checks. Pure: no storage, no UI.
## Run headless from game/.

const Climate := preload("res://domain/p6_climate.gd")
const Slot := preload("res://domain/p6_state.gd")
const Kind := preload("res://app/p6_run_kind.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P3Rules := preload("res://domain/p3_rules.gd")
const Town := preload("res://domain/p4_month_state.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const SeasonReplay := preload("res://app/p6_replay_diagnostic.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_calendar_and_rollover()
	_test_climate_tables()
	_test_seasonal_food_and_heating()
	_test_historical_default_identical()
	_test_modifier_validation()
	_test_household_priority_and_override()
	_test_deterministic_climate()
	_test_winter_paths()
	_test_in_memory_replay()
	print("test_p6_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


@warning_ignore("integer_division")
func _floor_pct(value: int, pct: int) -> int:
	return value * pct / 100


@warning_ignore("integer_division")
func _div(a: int, b: int) -> int:
	return a / b


func _test_calendar_and_rollover() -> void:
	var normal := Slot.opening("normal")
	var winter := Slot.opening("winter")
	_eq(Climate.date_label(normal.climate()), "March 1250", "Normal opens March 1250")
	_eq(Climate.date_label(winter.climate()), "October 1250", "winter challenge opens October 1250")
	_eq(normal.town.month, 1, "run month index stays the P4 month 1")
	var expected_seasons := ["winter", "winter", "spring", "spring", "spring", "summer", "summer", "summer",
		"autumn", "autumn", "autumn", "winter"]
	for moy in range(1, 13):
		var index := 1250 * 12 + moy - 1
		_eq(Climate.month_of_year(index), moy, "month of year %d" % moy)
		_eq(Climate.season_kind(Climate.season_index(index)), expected_seasons[moy - 1], "season of %s" % Climate.MONTH_NAMES[moy - 1])
	# Town month 10 is December 1250, 11 January 1251: the year rolls at January.
	var december := Climate.view(normal.calendar, 10)
	var january := Climate.view(normal.calendar, 11)
	_eq([december.month, december.year, december.season], [12, 1250, "winter"], "December 1250")
	_eq([january.month, january.year, january.season], [1, 1251, "winter"], "January 1251")
	_eq(january.season_index, december.season_index, "December and January share one winter")
	_eq(Climate.season_label(december.season_index), "Winter 1250–51", "winter label spans the year")
	var february := Climate.view(normal.calendar, 12)
	var march := Climate.view(normal.calendar, 13)
	_eq([february.month, february.year, february.season], [2, 1251, "winter"], "February 1251 still winter")
	_eq([march.month, march.year, march.season], [3, 1251, "spring"], "March 1251 is spring")
	_eq(march.season_index, february.season_index + 1, "season index advances at March")
	_eq(Climate.season_label(march.season_index), "Spring 1251", "spring label")
	_eq(Climate.short_date(january), "Jan 1251", "short date")
	for m in range(1, 49):
		var view := Climate.view(normal.calendar, m)
		_eq(view.index, Slot.NORMAL_ORIGIN + m - 1, "month index independent of date arithmetic %d" % m)
		_eq(view.next_season, Climate.season_kind(view.season_index + 1), "next season %d" % m)
	_eq(Climate.view(winter.calendar, 3).season_index, Slot.WINTER_SEASON, "challenge December is the challenge winter")
	_eq(Climate.view(winter.calendar, 6).month, 3, "town month 6 of the challenge is March")
	_check(Climate.view(normal.calendar, 0).is_empty(), "month 0 has no climate")
	_check(Climate.validate_calendar(normal.calendar).is_empty() and Climate.validate_calendar(winter.calendar).is_empty(), "fixture calendars valid")
	var bad := normal.calendar.duplicate(true)
	bad.fixed[0].months[0] = "severe"
	bad.fixed[0].outlook = "mild"
	_check(not Climate.validate_calendar(bad).is_empty(), "severity outside the fixed outlook band rejected")


func _test_climate_tables() -> void:
	var base := {"spring": 100, "summer": 125, "autumn": 150, "winter": 50}
	var factor := {"mild": [6, 5], "normal": [1, 1], "severe": [4, 5]}
	for season in base:
		for severity in Climate.SEVERITIES:
			var exact: int = base[season] * factor[severity][0]
			_eq(exact % factor[severity][1], 0, "%s %s food multiplier is an exact integer" % [season, severity])
			var pct := _div(exact, factor[severity][1])
			_eq(Climate.FOOD_PCT[season][severity], pct, "%s %s food percentage" % [season, severity])
			_check(pct > 0, "%s %s keeps a positive yield" % [season, severity])
	_eq(Climate.HEATING_PCT.summer, {"mild": 0, "normal": 0, "severe": 0}, "summer needs no heating")
	_eq(Climate.HEATING_PCT.spring, {"mild": 50, "normal": 100, "severe": 150}, "spring heating")
	_eq(Climate.HEATING_PCT.autumn, Climate.HEATING_PCT.spring, "autumn heating equals spring")
	_eq(Climate.HEATING_PCT.winter, {"mild": 150, "normal": 200, "severe": 300}, "winter heating double, adjusted by severity")
	for outlook in Climate.OUTLOOKS:
		_check(not (Climate.BANDS[outlook] as Array).is_empty(), outlook + " band")
	_eq(Climate.outlook_text("harsh", "winter"), "Harsh: normal or severe months; food work 40–50%, heating 200–300% of the usual need", "harsh winter outlook text")
	_eq(Climate.outlook_text("typical", "summer"), "Typical: mild, normal or severe months; food work 100–150%, no heating", "summer outlook text")


func _record(town: Town, modifiers: Dictionary, choices: Dictionary = {}) -> Dictionary:
	var values := Rules.baseline_choices(town.assignments, town.projects)
	for id in choices:
		values[id] = choices[id]
	var errors: Array[String] = []
	var record := Rules.simulate(town.to_opening(), town.fixture_inputs, Rules.plan_from_choices(values, town.project_ids()), errors, modifiers)
	_check(errors.is_empty() and not record.is_empty(), "simulation succeeds %s" % [errors])
	return record


func _conserved(record: Dictionary, label: String) -> void:
	var opening := 0
	var closing := 0
	var flow := 0
	for r in Rules.RESOURCE_IDS:
		var e: Dictionary = record.ledger[r]
		opening += e.opening
		closing += e.closing
		flow += e.background_applied + e.production - e.household_topup - e.project_upfront_paid - e.project_work_paid - e.housing_paid
		_eq(e.closing, e.opening + e.background_applied + e.production - e.household_topup - e.project_upfront_paid - e.project_work_paid - e.housing_paid, label + " ledger " + r)
	_eq(closing - opening, flow, label + " net stock conservation")


func _test_seasonal_food_and_heating() -> void:
	var town := Town.make_fixture()
	var people := P3Rules.population_total(town.population)
	var heat_demand: int = people * town.fixture_inputs.need_per_100_people.heating
	for season in Climate.FOOD_PCT:
		for severity in Climate.SEVERITIES:
			var label := "%s %s" % [season, severity]
			var modifiers := {"food_output_pct": Climate.FOOD_PCT[season][severity], "heating_need_pct": Climate.HEATING_PCT[season][severity]}
			var record := _record(town, modifiers)
			_eq(record.workforce.assigned, town.assignments, label + ": same worker assignment")
			_eq(record.workforce.output.food, _floor_pct(16, modifiers.food_output_pct), label + ": food output rounded once at the aggregate")
			_eq(record.ledger.food.production, record.workforce.output.food, label + ": food production equals job output")
			_eq([record.workforce.output.wood, record.workforce.output.stone], [8, 2], label + ": wood and stone unchanged")
			_eq(record.ledger.coin.background_applied, 3, label + ": coin unchanged")
			_eq(record.needs.food.required, 12, label + ": food consumption unchanged")
			_eq(record.needs.heating.required, P3Rules.ceil_div(heat_demand * modifiers.heating_need_pct, 10000), label + ": heating need")
			_conserved(record, label)
	var spring := _record(town, {"food_output_pct": 100, "heating_need_pct": 100})
	var winter := _record(town, {"food_output_pct": 50, "heating_need_pct": 200})
	_eq([spring.workforce.output.food, winter.workforce.output.food], [16, 8], "8 workers x 2: spring 16, winter 8")
	_eq([spring.needs.heating.required, winter.needs.heating.required], [4, 8], "heating 4 in spring, double in winter")
	_eq(_record(town, {"food_output_pct": 125, "heating_need_pct": 0}).needs.heating.required, 0, "summer needs no wood")
	_eq(_record(town, {"food_output_pct": 40, "heating_need_pct": 300}).workforce.output.food, 6, "severe winter floor(6.4) = 6")
	_eq(_record(town, {"food_output_pct": 120, "heating_need_pct": 50}).workforce.output.food, 19, "mild spring floor(19.2) = 19")
	_eq(_record(town, {"food_output_pct": 40, "heating_need_pct": 300}).needs.heating.required, 12, "severe winter heating 12")
	# Odd populations round the need up once: 48 people, 300% -> ceil(14.4) = 15.
	var challenge := Slot.opening("winter").town
	_eq(_record(challenge, {"food_output_pct": 40, "heating_need_pct": 300}).needs.heating.required, 15, "48 people severe winter heating")
	_eq(_record(challenge, {"food_output_pct": 150, "heating_need_pct": 100}).needs.heating.required, 5, "48 people autumn heating ceil(4.8)")
	_eq(_record(challenge, {"food_output_pct": 120, "heating_need_pct": 150}).needs.heating.required, 8, "48 people severe autumn ceil(7.2)")


func _test_historical_default_identical() -> void:
	var town := Town.make_fixture()
	var errors: Array[String] = []
	for month in 30:
		var choices := P4Diagnostic.choices_for_month(town.month, town)
		var plan := Rules.plan_from_choices(choices, town.project_ids())
		var historical := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors)
		var neutral := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors, {"food_output_pct": 100, "heating_need_pct": 100})
		_check(not historical.is_empty(), "historical month %d" % town.month)
		_eq(Rules.record_text(neutral), Rules.record_text(historical), "100%% modifiers equal historical P4 in month %d" % town.month)
		var plan_obj := preload("res://domain/p4_plan.gd").from_baseline(town, errors)
		plan_obj.apply_edits(choices, errors)
		var resolution := preload("res://domain/p4_resolver.gd").resolve(town, plan_obj.freeze())
		_check(resolution.is_ok(), "historical resolver month %d" % town.month)
		_eq(Rules.record_text(resolution.get_outcome().record), Rules.record_text(historical), "default resolver unchanged month %d" % town.month)
		_check(Rules.check_outcome(resolution.get_outcome(), resolution.get_state()).is_empty(), "default check_outcome month %d" % town.month)
		town = resolution.get_state()
	_check(errors.is_empty(), "historical replay prefix has no errors %s" % [errors])
	# A climate-adjusted record must not validate as a plain P4 month.
	var fixture := Town.make_fixture()
	var plan := preload("res://domain/p4_plan.gd").from_baseline(fixture, errors)
	var winter := {"food_output_pct": 50, "heating_need_pct": 200}
	var adjusted := preload("res://domain/p4_resolver.gd").resolve(fixture, plan.freeze(), winter)
	_check(adjusted.is_ok(), "adjusted resolution")
	_check(not Rules.check_outcome(adjusted.get_outcome(), adjusted.get_state()).is_empty(), "adjusted month fails plain P4 validation")
	_check(Rules.check_outcome(adjusted.get_outcome(), adjusted.get_state(), winter).is_empty(), "adjusted month validates with its exact modifiers")
	_check(not Rules.check_outcome(adjusted.get_outcome(), adjusted.get_state(), {"food_output_pct": 60, "heating_need_pct": 200}).is_empty(), "other modifiers rejected")


func _test_modifier_validation() -> void:
	_check(Rules.validate_modifiers({}).is_empty(), "empty modifiers are historical")
	for bad in [{"food_output_pct": 100}, {"food_output_pct": 100, "heating_need_pct": 100, "x": 1},
			{"food_output_pct": 0, "heating_need_pct": 100}, {"food_output_pct": 100, "heating_need_pct": -1},
			{"food_output_pct": 1001, "heating_need_pct": 100}, {"food_output_pct": 100.0, "heating_need_pct": 100},
			{"food_output_pct": "100", "heating_need_pct": 100}]:
		_check(not Rules.validate_modifiers(bad).is_empty(), "invalid modifiers rejected %s" % [bad])
		var errors: Array[String] = []
		var town := Town.make_fixture()
		var record := Rules.simulate(town.to_opening(), town.fixture_inputs, Rules.plan_from_choices(Rules.baseline_choices(town.assignments, []), []), errors, bad)
		_check(record.is_empty() and not errors.is_empty(), "simulation refuses invalid modifiers %s" % [bad])


func _test_household_priority_and_override() -> void:
	var town := Town.make_fixture()
	town.stocks.wood = 10
	town.assignments = {"food": 8, "stone": 2, "wood": 0}
	var severe := {"food_output_pct": 40, "heating_need_pct": 300}
	var commission := {"commission_kind": "farm", "commission_workers": 4}
	var protected := _record(town, severe, commission)
	_eq(protected.needs.heating.required, 12, "severe winter heating for 40 people")
	_eq([protected.needs.heating.supplied, protected.needs.heating.unmet], [10, 2], "households are served first")
	_eq(protected.commission.status, Rules.STATUS_BLOCKED, "the commission cannot take household wood")
	_check(protected.allocation_order.find(Rules.NEED_STEP_PREFIX + "heating") < protected.allocation_order.find(Rules.HOUSING_STEP), "needs before housing")
	_eq(protected.ledger.wood.housing_paid, 0, "no wood left for housing")
	var reserved := commission.duplicate()
	reserved["commission_reserve"] = true
	var override := _record(town, severe, reserved)
	_eq(override.commission.status, Rules.STATUS_PROGRESSED, "override funds the project first")
	_eq([override.needs.heating.supplied, override.needs.heating.unmet, override.needs.heating.diverted_by_override], [0, 12, 10], "override shortage is explicit")
	_conserved(override, "override")
	_check(override.migration.hardship, "override shortage is hardship")
	var mild := _record(town, {"food_output_pct": 150, "heating_need_pct": 0}, commission)
	_eq(mild.needs.heating.unmet, 0, "summer has no heating shortage")
	_eq(mild.housing.built, 1, "housing keeps its place before normal projects")
	_eq([mild.commission.status, mild.commission.upfront.wood.paid], [Rules.STATUS_STALLED, 6], "the normal project gets the wood left after housing")


func _test_deterministic_climate() -> void:
	var normal := Slot.opening("normal")
	var seen := {}
	var outlooks := {}
	for m in range(1, 241):
		var view := Climate.view(normal.calendar, m)
		_check(view == Climate.view(normal.calendar, m), "climate is a pure function of the month %d" % m)
		_check((Climate.BANDS[view.outlook] as Array).has(view.severity), "severity inside the outlook band %d" % m)
		_eq(view.food_pct, Climate.FOOD_PCT[view.season][view.severity], "food effect from the table %d" % m)
		_eq(view.heating_pct, Climate.HEATING_PCT[view.season][view.severity], "heating effect from the table %d" % m)
		var next_month := Climate.view(normal.calendar, m + 1)
		if next_month.season_index == view.season_index + 1:
			_eq(next_month.outlook, view.next_outlook, "outlook shown in advance is the outlook that applies %d" % m)
		seen[view.severity] = true
		outlooks[view.outlook] = true
	_eq(seen.size(), 3, "mild, normal and severe all occur in 20 years")
	_eq(outlooks.size(), 3, "all outlooks occur in 20 years")
	_eq([Climate.view(normal.calendar, 1).severity, Climate.view(normal.calendar, 2).severity, Climate.view(normal.calendar, 3).severity],
		["normal", "normal", "mild"], "precommitted spring 1250")
	var winter := Slot.opening("winter")
	var months := []
	for m in range(1, 6):
		months.append(Climate.view(winter.calendar, m).severity)
	_eq(months, ["normal", "severe", "severe", "severe", "normal"], "precommitted challenge October to February")
	_eq(Climate.view(winter.calendar, 1).next_outlook, "harsh", "harsh winter announced in October")
	var other := normal.calendar.duplicate(true)
	other.seed = 99
	var differs := false
	for m in range(4, 64):
		differs = differs or Climate.view(other, m).severity != Climate.view(normal.calendar, m).severity
	_check(differs, "the seed drives unfixed seasons")
	for value in [0, 1, 12345, Climate.INDEX_MAX]:
		var h := Climate.mix(Climate.SEED_MAX, value, 2)
		_check(h >= 0 and h <= Climate.MASK32, "hash stays 32-bit %d" % value)


## Seals one month with job assignments through the P6 run kind (in memory).
func _step(kind, slot: Slot, jobs: Dictionary) -> Array:
	var errors: Array[String] = []
	var plan = kind.open_plan(slot, errors)
	var edits := {}
	for job in jobs:
		edits[Rules.ASSIGN_PREFIX + job] = jobs[job]
	if not edits.is_empty():
		_check(plan.apply_edits(edits, errors), "plan %s accepted %s" % [jobs, errors])
	var frozen = plan.freeze()
	var forecast = kind.project(slot, frozen)
	var step = kind.resolve(slot, frozen)
	_check(step.is_ok() and forecast.is_ok(), "month resolves")
	_eq(Rules.record_text(forecast.get_record()), Rules.record_text(step.get_outcome().record), "forecast equals resolution")
	return [step.get_state(), step.get_outcome().record]


func _play(jobs_by_month: Array) -> Array:
	var kind = Kind.new("winter")
	var slot: Slot = kind.make_initial_state()
	var trace := []
	for jobs in jobs_by_month:
		if slot.objective.status != "active":
			break
		var result := _step(kind, slot, jobs)
		slot = result[0]
		trace.append({"food": result[1].ledger.food.closing, "wood": result[1].ledger.wood.closing,
			"food_unmet": result[1].needs.food.unmet, "heat_unmet": result[1].needs.heating.unmet, "heat": result[1].needs.heating.required,
			"made": result[1].workforce.output.food, "met": slot.objective.met, "status": slot.objective.status})
	return [slot, trace]


func _test_winter_paths() -> void:
	var start := Slot.opening("winter")
	_eq([start.town.population.adults, P3Rules.population_total(start.town.population), start.town.housing_units], [16, 48, 12], "challenge town")
	var unchanged := {"food": 6, "stone": 8, "wood": 2}
	var result := _play([unchanged, unchanged, unchanged])
	var trace: Array = result[1]
	_eq(trace[0], {"food": 18, "wood": 5, "food_unmet": 0, "heat_unmet": 0, "heat": 5, "made": 18, "met": 0, "status": "active"}, "unchanged October")
	_eq(trace[1], {"food": 17, "wood": 1, "food_unmet": 0, "heat_unmet": 0, "heat": 8, "made": 14, "met": 0, "status": "active"}, "unchanged November (severe)")
	_eq([trace[2].heat, trace[2].heat_unmet, trace[2].status], [15, 10, "failed"], "unchanged December misses 10 heating wood and fails")
	_eq(trace.size(), 3, "failed attempt accepts no further months")
	var plan := {"food": 10, "stone": 0, "wood": 6}
	result = _play([plan, plan, plan, plan, plan])
	trace = result[1]
	var expected := [[30, 13, 5, 30, 0], [39, 17, 8, 24, 0], [32, 14, 15, 8, 1], [25, 11, 15, 8, 2], [20, 13, 10, 10, 3]]
	for i in expected.size():
		_eq([trace[i].food, trace[i].wood, trace[i].heat, trace[i].made, trace[i].met], expected[i], "documented path month %d" % (i + 1))
		_eq([trace[i].food_unmet, trace[i].heat_unmet], [0, 0], "documented path fully supplied %d" % (i + 1))
	_eq(result[0].objective.status, "complete", "documented path completes")
	_eq(Climate.date_label(result[0].climate()), "March 1251", "complete in March 1251")
	var all_wood := {"food": 6, "stone": 0, "wood": 10}
	result = _play([all_wood, all_wood, all_wood, all_wood, all_wood])
	trace = result[1]
	_eq([trace.size(), trace[3].food_unmet, trace[3].status], [4, 5, "failed"], "wood-only stockpile runs out of food in January")
	var late := _play([unchanged, unchanged, {"food": 9, "stone": 0, "wood": 7}, {"food": 8, "stone": 0, "wood": 8}, {"food": 11, "stone": 0, "wood": 5}])
	trace = late[1]
	_eq([trace[2].heat_unmet, trace[3].heat_unmet, trace[3].food_unmet], [0, 0, 0], "late reaction survives December and January")
	_eq([trace[4].food_unmet, late[0].objective.status], [4, "failed"], "late reaction without autumn stores fails in February")
	var hard := _play([{"food": 0, "stone": 16, "wood": 0}, {"food": 0, "stone": 16, "wood": 0}])
	trace = hard[1]
	_check(trace[1].food_unmet > 0 and trace[1].status == "active", "hardship before December does not end the attempt")
	_eq(hard[0].objective.met, 0, "pre-winter months never count")
	var normal_kind = Kind.new("normal")
	var normal: Slot = normal_kind.make_initial_state()
	for i in 13:
		normal = _step(normal_kind, normal, {})[0]
	_eq(normal.objective, {"met": 0, "status": "active"}, "Normal has no objective through its first winter")


func _test_in_memory_replay() -> void:
	var first := SeasonReplay.replay()
	var second := SeasonReplay.replay()
	_check(first.complete, "120-month seasonal replay completes %s" % [first.errors])
	_eq(first.sha256, second.sha256, "two independent seasonal replays agree")
	_eq(first.months, SeasonReplay.MONTHS, "replay covers 120 months")
	_eq(first.coverage.new_years, 10, "ten January rollovers")
	_eq(first.coverage.outside_band, 0, "every month inside its outlook band")
	_eq(first.coverage.summer, 30, "thirty summer months")
	_check(first.coverage.zero_heating >= 30, "every summer month needs no heating")
	for key in ["mild", "normal", "severe", "spring", "summer", "autumn", "winter"]:
		_check(first.coverage[key] > 0, "replay covers " + key)
	var result := SeasonReplay.run()
	_check(result.ok and result.agree, "diagnostic run ok")
	_check(SeasonReplay.format_status(result).begins_with("P6 seasonal replay: SELF-MATCH") or SeasonReplay.format_status(result).begins_with("P6 seasonal replay: MATCH"), "diagnostic status is honest")
	print("P6 seasonal in-memory replay SHA-256 ", first.sha256)
