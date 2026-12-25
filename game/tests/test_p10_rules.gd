extends SceneTree
## P10 Chronicle and score rules: pure, in memory, no storage. Run headless
## from game/.

const Chronicle := preload("res://domain/p10_chronicle.gd")
const Slot := preload("res://domain/p10_state.gd")
const P9Slot := preload("res://domain/p9_state.gd")
const Kind := preload("res://app/p10_run_kind.gd")
const P9Kind := preload("res://app/p9_run_kind.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Crises := preload("res://domain/p8_crises.gd")
const Rules := preload("res://domain/p4_rules.gd")
const Town := preload("res://domain/p4_month_state.gd")
const Replay := preload("res://app/p10_replay_diagnostic.gd")
const PolicyReplay := preload("res://app/p9_replay_diagnostic.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const RecordsCodec := preload("res://persistence/p10_records_codec.gd")
const MARCH_1250 := 1250 * 12 + 2
const JUNE_1252 := 1252 * 12 + 5
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_arithmetic()
	_test_record_facts()
	_test_openings_and_runs()
	_test_challenge_routes()
	_test_estimate_and_seal()
	_test_development_after_completion()
	_test_p9_unchanged()
	_test_status_rules()
	_test_validation()
	_test_folding()
	_test_records()
	_test_replay()
	print("test_p10_rules: %d checks, %d failures" % [_checks, _failures])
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


func _kind(key: String) -> Kind:
	return Replay.make_kind(key)


## One Seal of slot with edits; null (and a failed check) when refused.
func _seal(kind: Kind, slot: Slot, edits: Dictionary = {}) -> Slot:
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	if plan == null or (not edits.is_empty() and not plan.apply_edits(edits, errors)):
		_check(false, "plan accepted %s" % [errors])
		return null
	var step: Variant = kind.resolve(slot, plan.freeze())
	_check(step.is_ok(), "month resolves %s" % [step.get_errors() if not step.is_ok() else []])
	return step.get_state() if step.is_ok() else null


## Routes a fixed Score challenge plan until it ends; returns the final slot.
func _route(first: Dictionary) -> Slot:
	var kind := _kind("scoring")
	var slot: Slot = kind.make_initial_state()
	for i in 6:
		if slot.is_finished():
			break
		var next := _seal(kind, slot, first if i == 0 else {})
		if next == null:
			break
		slot = next
	return slot


func _points(rows: Array) -> Array:
	var out := []
	for month in rows:
		out.append(month.points)
	return out


func _test_arithmetic() -> void:
	_eq([Chronicle.coverage_bp(0, 0), Chronicle.coverage_bp(5, 0), Chronicle.coverage_bp(12, 12), Chronicle.coverage_bp(13, 12)],
		[10000, 10000, 10000, 10000], "no requirement or full supply is full coverage")
	_eq([Chronicle.coverage_bp(11, 12), Chronicle.coverage_bp(10, 12), Chronicle.coverage_bp(6, 15), Chronicle.coverage_bp(0, 15), Chronicle.coverage_bp(10, 11)],
		[9166, 8333, 4000, 0, 9090], "coverage is floored basis points")
	_eq([Chronicle.shelter_bp(48, 40), Chronicle.shelter_bp(40, 40), Chronicle.shelter_bp(30, 40), Chronicle.shelter_bp(0, 40), Chronicle.shelter_bp(10, 0)],
		[10000, 10000, 7500, 0, 0], "homes coverage, 0 without residents")
	_eq([Chronicle.multiplier_bp(-5), Chronicle.multiplier_bp(0), Chronicle.multiplier_bp(27), Chronicle.multiplier_bp(100), Chronicle.multiplier_bp(250)],
		[10000, 10000, 12700, 20000, 20000], "pressure multiplier 100% + pressure, capped at 2x")
	_eq([Chronicle.points_of(40, 10000, 12700), Chronicle.points_of(40, 4000, 12700), Chronicle.points_of(40, 9166, 12700), Chronicle.points_of(36, 9090, 12900)],
		[50, 20, 46, 42], "points are floored exactly")
	_eq(Chronicle.points_of(0, 10000, 20000), 0, "no base, no points")
	_eq(Chronicle.points_of(Chronicle.BASE_MAX, 10000, 20000), Chronicle.BASE_MAX * 2, "largest base stays exact")
	_eq([Chronicle.points_of(Chronicle.BASE_MAX + 1, 10000, 10000), Chronicle.points_of(10, 10001, 10000), Chronicle.points_of(10, 10000, 20001), Chronicle.points_of(-1, 10000, 10000)],
		[-1, -1, -1, -1], "out of bounds inputs are refused, never wrapped")
	var inputs := Town.make_fixture().fixture_inputs
	_eq([Chronicle.development({"farm": 0, "quarry": 0}, inputs), Chronicle.development({"farm": 2, "quarry": 1}, inputs)], [0, 17],
		"development: one point per permanent extra job place")


func _record(town: Variant, modifiers: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var plan := Rules.plan_from_choices(Rules.baseline_choices(town.assignments, town.projects), town.project_ids())
	var record := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors, modifiers)
	_check(errors.is_empty() and not record.is_empty(), "simulation succeeds %s" % [errors])
	return record


## Score facts from real month records: zero needs, no homes, no residents.
func _test_record_facts() -> void:
	var modifiers := Policy.modifiers(Crises.modifiers({"food_output_pct": 100, "heating_need_pct": 0}, []), Policy.DEFAULTS)
	var town := Town.make_fixture()
	var record := _record(town, modifiers)
	_eq(record.needs.heating.required, 0, "fixture month with no heating need")
	var facts := Chronicle.score_facts(record, town.fixture_inputs, MARCH_1250)
	_eq([facts.population, facts.development, facts.homes, facts.heating_bp, facts.shelter_bp, facts.pressure, facts.multiplier_bp],
		[40, 0, 40, 10000, 10000, 0, 10000], "zero heating need counts as fully covered")
	_eq(facts.points, Chronicle.points_of(40, facts.coverage_bp, 10000), "pressure 0 scores the covered residents")
	var homeless := Town.make_fixture()
	homeless.housing_units = 0
	var lost := Chronicle.score_facts(_record(homeless, modifiers), homeless.fixture_inputs, JUNE_1252)
	_eq([lost.homes, lost.shelter_bp, lost.coverage_bp, lost.points], [0, 0, 0, 0], "no homes: nothing is covered, nothing scores")
	# A month that opens with nobody (the score rule alone; no fixture starts empty).
	var empty := record.duplicate(true)
	empty.opening.population = {"adults": 0, "children": 0, "elderly": 0}
	var nobody := Chronicle.score_facts(empty, town.fixture_inputs, JUNE_1252)
	_eq([nobody.population, nobody.base, nobody.shelter_bp, nobody.points], [0, 0, 0, 0], "no residents: base and points 0")
	var built := Town.make_fixture()
	built.buildings = {"farm": 1, "quarry": 1}
	built.month = 5
	built.generation = 4
	built.next_project_seq = 3
	var developed := Chronicle.score_facts(_record(built, modifiers), built.fixture_inputs, MARCH_1250 + 100)
	_eq([developed.development, developed.base, developed.pressure, developed.multiplier_bp], [11, 51, 100, 20000], "buildings at the opening add development")
	_check(Chronicle.score_facts({}, town.fixture_inputs, MARCH_1250).is_empty(), "no record, no facts")


func _test_openings_and_runs() -> void:
	var normal := Slot.begin("normal")
	var p9 := P9Slot.establish("normal")
	_eq([normal.slot_key, normal.scenario, normal.serial, normal.started, normal.status, normal.total, normal.chronicle.size()],
		["normal", "normal", 1, 0, "active", 0, 0], "Normal opens run 1 without score")
	_check(normal.town.equals(p9.town) and normal.rng.equals(p9.rng) and normal.events.equals(p9.events) and normal.political == p9.political
		and normal.policy == p9.policy, "Normal nests the P9 Normal opening unchanged")
	var challenge := Slot.begin("scoring")
	_check(challenge.scenario == "governance" and challenge.town.equals(P9Slot.establish("governance").town) and challenge.month_index() == JUNE_1252,
		"the Score challenge nests the P9 Governance opening")
	var later := Slot.begin("normal", 7, 3)
	_eq([later.generation, later.started, later.serial, later.run_name()], [7, 7, 3, "normal_run_000003"], "a later run keeps its own number and opening generation")
	_check(later.town.equals(normal.town) and later.rng.equals(normal.rng) and later.events.equals(normal.events),
		"run numbers never change the simulation or its streams")
	_eq([Slot.run_name_of("normal", 1), Slot.run_name_of("scoring", 2)], ["normal_run_000001", "scoring_run_000002"], "stable run ids")
	var copy: Slot = later.duplicate_state()
	copy.chronicle.append({"x": 1})
	copy.folded.months = 9
	_check(later.chronicle.is_empty() and later.folded.months == 0, "duplicate_state copies the Chronicle deeply")
	var facts := normal.opening_facts()
	_eq([facts.index, facts.population, facts.homes, facts.development, facts.generation], [MARCH_1250, 40, 40, 0, 0], "Normal opening facts")
	_eq([challenge.opening_facts().population, challenge.opening_facts().homes], [40, 48], "Score challenge opening facts")


func _test_challenge_routes() -> void:
	var unchanged := _route({})
	_eq([unchanged.status, unchanged.total, _points(unchanged.chronicle)], ["overthrown", 20, [20, 0]], "unchanged: June scores 20, the overthrow 0, June kept")
	_eq([unchanged.chronicle[0].food_bp, unchanged.chronicle[0].food_withheld, unchanged.chronicle[0].survived, unchanged.chronicle[1].survived],
		[4000, 8, true, false], "harsh policies: withheld rations lower coverage")
	_eq(unchanged.objective.status, "overthrown", "the nested settlement agrees")
	var prepared := _route(Replay.PREPARED)
	_eq([prepared.status, prepared.total, _points(prepared.chronicle)], ["complete", 152, [50, 51, 51]], "prepared: complete with 152")
	_eq([prepared.chronicle[0].pressure, prepared.chronicle[1].pressure, prepared.chronicle[2].pressure, prepared.chronicle[2].multiplier_bp],
		[27, 28, 29, 12900], "the multiplier follows world pressure month by month")
	var underfed := _route(Replay.UNDERFED)
	_eq([underfed.status, underfed.total, _points(underfed.chronicle)], ["failed", 130, [46, 42, 42]], "underfed: three survived months, 130 points, failed")
	var people := []
	var food := []
	for month in underfed.chronicle:
		people.append(month.population)
		food.append(month.food_bp)
	_eq([people, food], [[40, 40, 36], [9166, 8333, 9090]], "real shortages lower the score; those who left no longer count")
	_eq(underfed.chronicle[1].emigrants, 4, "two hard months make people leave")
	_eq(underfed.objective.status, "active", "the nested P9 Governance attempt itself never ended")
	var kind := _kind("scoring")
	var errors: Array[String] = []
	var step: Variant = kind.resolve(underfed, kind.open_plan(underfed, errors).freeze())
	_check(not step.is_ok(), "an ended challenge cannot be sealed again")


## Before every Seal the estimate equals the sealed facts; the forecast draws
## nothing and the same baseline always resolves the same row (no reroll).
func _test_estimate_and_seal() -> void:
	var kind := _kind("scoring")
	var slot: Slot = kind.make_initial_state()
	var errors: Array[String] = []
	for i in 3:
		var plan: Variant = kind.open_plan(slot, errors)
		if i == 0:
			_check(plan.apply_edits(Replay.PREPARED, errors), "prepared plan accepted")
		var frozen: Variant = plan.freeze()
		var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
		var estimate := Chronicle.estimate(kind.project(slot, frozen).get_record(), slot.town.fixture_inputs, slot.month_index())
		_eq([slot.rng.get_draw_count(), slot.events.get_draw_count()], draws, "the estimate draws nothing (month %d)" % (i + 1))
		_eq(slot.total, [0, 50, 101][i], "no score before the Seal (month %d)" % (i + 1))
		var first: Variant = kind.resolve(slot, frozen)
		var again: Variant = kind.resolve(slot, frozen)
		var row: Dictionary = first.get_state().chronicle.back()
		_eq(_canon(row), _canon(again.get_state().chronicle.back()), "the same Seal gives the same row (month %d)" % (i + 1))
		for key in estimate:
			_eq(row[key], estimate[key], "estimate %s equals the Seal (month %d)" % [key, i + 1])
		_eq(slot.chronicle.size(), i, "resolving never touches the baseline")
		slot = first.get_state()


## Development counts only from the month after a building is completed.
func _test_development_after_completion() -> void:
	var kind := _kind("normal")
	var slot: Slot = kind.make_initial_state()
	slot = _seal(kind, slot, {"commission_kind": "farm", "commission_workers": 4})
	if slot == null:
		return
	var month: Dictionary = slot.chronicle.back()
	_eq([month.projects_started.farm, month.development, slot.town.buildings.farm], [1, 0, 0], "a started Farm adds nothing")
	slot = _seal(kind, slot)
	if slot == null:
		return
	month = slot.chronicle.back()
	_eq([month.projects_completed.farm, month.development, slot.town.buildings.farm], [1, 0, 1], "a Farm completed this month counts only next month")
	slot = _seal(kind, slot)
	if slot == null:
		return
	month = slot.chronicle.back()
	_eq([month.development, month.base], [6, month.population + 6], "from the next month the Farm adds its 6 job places")
	_check(Chronicle.events_of(slot.chronicle[1]).has("built") and Chronicle.events_of(slot.chronicle[0]).has("started"), "start and completion are highlighted")
	_check(Chronicle.validate(slot.chronicle, slot.folded, slot.opening_facts()).is_empty(), "the development chronicle validates")


## The nested settlement resolves exactly as the P9 slot would.
func _test_p9_unchanged() -> void:
	var kind := _kind("normal")
	var p9kind := P9Kind.new("normal")
	var slot: Slot = kind.make_initial_state()
	var p9: Variant = p9kind.make_initial_state()
	var errors: Array[String] = []
	for month in 24:
		var edits := P4Diagnostic.choices_for_month(slot.town.month, slot.town)
		edits.merge(PolicyReplay.normal_policy_edits(slot.town.month, slot))
		var plan: Variant = kind.open_plan(slot, errors)
		var p9plan: Variant = p9kind.open_plan(p9, errors)
		_check(plan.apply_edits(edits, errors) and p9plan.apply_edits(edits, errors), "same plan month %d %s" % [month + 1, errors])
		var a: Variant = kind.resolve(slot, plan.freeze())
		var b: Variant = p9kind.resolve(p9, p9plan.freeze())
		_check(a.is_ok() and b.is_ok(), "both resolve month %d" % (month + 1))
		if not a.is_ok() or not b.is_ok():
			return
		var next: Slot = a.get_state()
		var other: Variant = b.get_state()
		_check(next.town.equals(other.town) and next.rng.equals(other.rng) and next.events.equals(other.events)
			and _canon(next.politics) == _canon(other.politics) and _canon(next.crisis) == _canon(other.crisis)
			and _canon(next.policy_record) == _canon(other.policy_record) and _canon(next.crises) == _canon(other.crises)
			and next.objective == other.objective, "P10 month %d is the P9 month exactly" % (month + 1))
		_eq(Rules.record_text(a.get_outcome().record), Rules.record_text(b.get_outcome().record), "same month record %d" % (month + 1))
		slot = next
		p9 = other
		if slot.is_finished():
			break
	_eq(slot.chronicle.size(), slot.town.month - 1, "one row per sealed month")


func _synthetic(index_offset: int, previous_total: int, survived: bool = true) -> Dictionary:
	var index := MARCH_1250 + index_offset
	var pressure := Crises.pressure(index)
	var multiplier := Chronicle.multiplier_bp(pressure)
	var points := Chronicle.points_of(40, 10000, multiplier) if survived else 0
	var stocks := {"coin": 40, "food": 60, "stone": 24, "wood": 30}
	return {
		"base": 40, "coverage_bp": 10000, "crises": [], "crises_began": [], "crises_ended": [], "development": 0, "emigrants": 0,
		"food_bp": 10000, "food_required": 12, "food_supplied": 12, "food_withheld": 0, "generation": index_offset + 1,
		"heating_bp": 10000, "heating_required": 4, "heating_supplied": 4, "homes": 40, "immigrants": 0, "index": index,
		"legitimacy_after": 60, "multiplier_bp": multiplier, "points": points, "policy": Policy.DEFAULTS.duplicate(),
		"policy_changed": [], "population": 40, "population_after": 40, "pressure": pressure, "projects_cancelled": 0,
		"projects_completed": {"farm": 0, "quarry": 0}, "projects_started": {"farm": 0, "quarry": 0}, "risk_bp": 0,
		"shelter_bp": 10000, "stocks_after": stocks.duplicate(), "stocks_before": stocks.duplicate(), "survived": survived,
		"total": previous_total + points, "unrest_after": 0, "unrest_before": 0, "weather": "normal",
	}


func _synthetic_rows(count: int) -> Array:
	var rows := []
	var total := 0
	for i in count:
		var month := _synthetic(i, total)
		total = month.total
		rows.append(month)
	return rows


func _opening() -> Dictionary:
	return {"development": 0, "generation": 0, "homes": 40, "index": MARCH_1250, "population": 40,
		"stocks": {"coin": 40, "food": 60, "stone": 24, "wood": 30}}


func _test_status_rules() -> void:
	var empty := Chronicle.empty_folded()
	_eq(Chronicle.status_of("normal", [], empty), "active", "an opening is active")
	var rows := _synthetic_rows(3)
	_eq(Chronicle.status_of("normal", rows, empty), "active", "Normal is endless")
	var lost := rows.duplicate(true)
	lost[2] = _synthetic(2, rows[1].total, false)
	_eq(Chronicle.status_of("normal", lost, empty), "overthrown", "an overthrow ends a Normal run")
	_eq(Chronicle.status_of("scoring", lost, empty), "overthrown", "an overthrow takes precedence in the challenge")
	_eq(Chronicle.status_of("scoring", rows.slice(0, 2), empty), "active", "two months: still active")
	_eq(Chronicle.status_of("scoring", rows, empty), "complete" if rows[2].total >= Chronicle.CHALLENGE_TARGET else "failed", "judged after three months")
	var short := rows.duplicate(true)
	short[2].total = 149
	_eq(Chronicle.status_of("scoring", short, empty), "failed", "below the target after three months fails")
	short[2].total = 150
	_eq(Chronicle.status_of("scoring", short, empty), "complete", "the target with three survived months completes")
	var quiet: Dictionary = rows[0]
	_eq(Chronicle.events_of(quiet), [] as Array[String], "a quiet, fully supplied month has no event")
	_check(not Chronicle.is_important(quiet), "quiet months are not highlighted")
	var busy := _synthetic(0, 0, false)
	busy.crises_began = ["drought_severe"]
	busy.policy_changed = ["taxation"]
	busy.food_bp = 5000
	busy.emigrants = 4
	_eq(Chronicle.events_of(busy), ["overthrown", "crisis_began", "policy", "shortage", "left"] as Array[String], "events in a fixed order")


func _test_validation() -> void:
	var rows := _synthetic_rows(5)
	var empty := Chronicle.empty_folded()
	_check(Chronicle.validate(rows, empty, _opening()).is_empty(), "a consistent chronicle validates")
	for name in ["points", "total", "order", "generation", "people", "stores", "coverage", "supply", "pressure", "weather", "opening",
			"after overthrow", "development"]:
		var tampered := rows.duplicate(true)
		_tamper_rows(name, tampered)
		_check(not Chronicle.validate(tampered, empty, _opening()).is_empty(), "tampered %s rejected" % name)
	var folded := empty.duplicate()
	folded.months = 1
	_check(not Chronicle.validate(rows, folded, _opening()).is_empty(), "folding before the list is full is rejected")
	var noisy := empty.duplicate()
	noisy.points = 5
	_check(not Chronicle.validate(rows, noisy, _opening()).is_empty(), "an empty fold must be all zero")


func _tamper_rows(name: String, r: Array) -> void:
	match name:
		"points":
			r[2].points += 1
		"total":
			r[3].total += 1
		"order":
			r[1].index += 1
		"generation":
			r[4].generation = 9
		"people":
			r[2].population_after = 41
		"stores":
			r[0].stocks_after.food = 1
		"coverage":
			r[1].food_bp = 9000
		"supply":
			r[1].food_supplied = 13
		"pressure":
			r[1].pressure = 50
		"weather":
			r[1].weather = "stormy"
		"opening":
			r[0].population = 41
		"after overthrow":
			r[2].survived = false
		"development":
			r[0].development = 6


func _test_folding() -> void:
	var all := _synthetic_rows(Chronicle.MAX_ROWS + 25)
	var kept := []
	var folded := Chronicle.empty_folded()
	for month in all:
		Chronicle.append(kept, folded, month)
	_eq([kept.size(), folded.months], [Chronicle.MAX_ROWS, 25], "the oldest months fold beyond MAX_ROWS")
	_eq(kept.back().total, all.back().total, "folding never changes the total")
	var points := 0
	for i in 25:
		points += all[i].points
	_eq(folded.points, points, "folded points are exact")
	_check(Chronicle.validate(kept, folded, _opening()).is_empty(), "a folded chronicle validates")
	var whole := Chronicle.summary(all, Chronicle.empty_folded())
	var part := Chronicle.summary(kept, folded)
	for key in ["months", "survived", "score", "first_index", "last_index", "peak_population", "peak_development", "crises", "completed",
			"policy_changes", "shortage_months", "final_population"]:
		_eq(part[key], whole[key], "summary %s survives folding" % key)
	_check(Chronicle.summary([], Chronicle.empty_folded()).months == 0, "an opening has no months")


func _test_records() -> void:
	var lost := _route({})
	_check(RecordBook.record_of(lost).is_empty(), "the Score challenge never makes a record")
	var normal := Slot.begin("normal")
	_check(RecordBook.record_of(normal).is_empty(), "an active run has no record")
	var ended: Slot = normal.duplicate_state()
	ended.chronicle = _synthetic_rows(3)
	ended.chronicle[2] = _synthetic(2, ended.chronicle[1].total, false)
	ended.total = ended.chronicle[2].total
	ended.status = "overthrown"
	ended.generation = 3
	var record := RecordBook.record_of(ended)
	_eq([record.id, record.serial, record.months, record.survived, record.score, record.reason, record.rules, record.start_index, record.end_index],
		["normal_run_000001", 1, 3, 2, ended.total, "overthrown", Chronicle.RULES_ID, MARCH_1250, MARCH_1250 + 2], "final record of an ended run")
	_check(RecordsCodec.record_errors(record).is_empty(), "the record is consistent %s" % [RecordsCodec.record_errors(record)])
	for change in [["id", "normal_run_000002"], ["survived", 3], ["months", 0], ["reason", "abandoned"], ["slot", "scoring"], ["best_points", ended.total + 1]]:
		var bad := record.duplicate()
		bad[change[0]] = change[1]
		_check(not RecordsCodec.record_errors(bad).is_empty(), "inconsistent record rejected %s" % [change])


func _test_replay() -> void:
	var result := Replay.run()
	_check(result.complete and result.agree and result.ok and result.pinned, "P10 replay completes twice and matches verified pin %s" % [result.errors])
	_eq(result.sha256.length(), 64, "replay digest")
	_check(result.pinned == (not Replay.PINNED_SHA256.is_empty()), "pin state reported honestly")
	if result.complete:
		_eq([result.routes.prepared.total, result.routes.unchanged.total, result.routes.underfed.total], [152, 20, 130], "replay challenge totals")
		_eq([result.routes.steady.status, result.routes.steady.months], ["active", Replay.STEADY_MONTHS], "steady Normal survives more than 100 months")
		_check(result.routes.schedule.status == "overthrown" and result.routes.schedule.record, "the scheduled Normal run ends with a valid record")
	_check(Replay.format_status(result).begins_with("P10 chronicle replay: "), "status line")
