extends SceneTree
## P12 balance rules, in memory (no storage, no UI), through the real P12
## simulation (P12Rules.simulate) and month resolver (P12Month): finite
## storage and overflow, no spoilage or maintenance, uncapped Coin, tiered
## and locked expansion costs, the logging camp, the housing target and two
## homes a month, cover for the sick (jobs, projects, the same-month
## commission), work-based taxes, the persistent tax burden and Very high
## erosion, the rebalanced crises, the milestone and survival score,
## forecast/Seal parity, labor and ledger conservation over long scripted
## runs, the Sick harvest routes and the isolation of the earlier rules.
const Rules := preload("res://domain/p12_rules.gd")
const Town := preload("res://domain/p12_town.gd")
const Slot := preload("res://domain/p12_state.gd")
const Month := preload("res://domain/p12_month.gd")
const Tax := preload("res://domain/p12_policy.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const PlanScript := preload("res://domain/p12_plan.gd")
const Strategy := preload("res://app/p12_strategy.gd")
const Replay := preload("res://app/p12_replay_diagnostic.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const OldCrises := preload("res://domain/p8_crises.gd")
const OldRules := preload("res://domain/p4_rules.gd")
const OldSlot := preload("res://domain/p11_state.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_opening()
	_test_storage()
	_test_no_spoilage_or_maintenance()
	_test_costs()
	_test_logging_camp()
	_test_housing()
	_test_cover()
	_test_commission_cover()
	_test_taxes()
	_test_politics()
	_test_crises()
	_test_score()
	_test_plan_rules()
	_test_month_parity()
	_test_long_runs()
	_test_harvest()
	_test_isolation()
	print("test_p12_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _crisis(absent: int = 0, food_pct: int = 100, heating_pct: int = 100) -> Dictionary:
	return {"absent_pct": absent, "food_crisis_pct": 100, "food_output_pct": food_pct, "heating_need_pct": heating_pct, "wood_output_pct": 100}


func _stances(taxation: String = "normal", immigration: String = "controlled") -> Dictionary:
	return {"immigration": immigration, "rationing": "full", "taxation": taxation}


func _mods(absent: int = 0, taxation: String = "normal", immigration: String = "controlled", food_pct: int = 100, heating_pct: int = 100) -> Dictionary:
	return Tax.modifiers(_crisis(absent, food_pct, heating_pct), _stances(taxation, immigration), Legacy.empty_ranks(), Legacy.zero_carry())


func _plan(town: Variant, edits: Dictionary = {}) -> Dictionary:
	var choices := Rules.baseline_choices(town.assignments, town.projects)
	for id in edits:
		choices[id] = edits[id]
	return Rules.plan_from_choices(choices, town.project_ids())


func _sim(town: Variant, edits: Dictionary, modifiers: Dictionary) -> Dictionary:
	var errors: Array[String] = []
	var record := Rules.simulate(town.to_opening(), town.fixture_inputs, _plan(town, edits), errors, modifiers)
	_check(not record.is_empty(), "simulation ran: %s" % [errors])
	return record


# --- Opening ------------------------------------------------------------------------

func _test_opening() -> void:
	var town := Town.make_opening()
	_check(town.validate().is_empty(), "the P12 opening town is valid: %s" % [town.validate()])
	_eq(town.storage_capacity(), {"food": 150, "stone": 120, "wood": 120}, "base storage")
	_eq(town.job_capacity(), {"food": 30, "stone": 30, "wood": 40}, "base job places")
	_eq(town.fixture_inputs["background_flow"]["coin"], 0, "no flat Coin")
	var slot := Slot.open_p12("normal", 0, 1, Legacy.empty_ranks())
	_check(slot.validate().is_empty(), "the P12 Normal slot is valid: %s" % [slot.validate()])
	_eq([slot.month_index(), slot.political, slot.policy], [1250 * 12 + 2, {"legitimacy": 60, "unrest": 10}, Policy.DEFAULTS],
		"March 1250, Unrest 10, Legitimacy 60, default policies")
	var prepared := Slot.open_p12("normal", 0, 1, {"food": 0, "preparedness": 5, "stone": 0, "wood": 0})
	_eq(prepared.town.stocks["food"], 85, "Preparedness 5 opens with 25 more Food, within storage")
	_check(prepared.validate().is_empty(), "the prepared opening is valid")
	var harvest := Slot.open_p12("harvest", 0, 1, {"food": 5, "preparedness": 5, "stone": 5, "wood": 5})
	_check(harvest.validate().is_empty() and Legacy.is_zero_ranks(harvest.talents), "the challenge opens valid and without talents")
	# Starting Normal is viable: the default plan feeds and heats March.
	var record := _sim(town, {}, _mods())
	_eq([record["needs"]["food"]["unmet"], record["needs"]["heating"]["unmet"], record["migration"]["overcrowded_by"]], [0, 0, 0],
		"the unchanged opening month is fully supplied")
	_eq(record["ledger"]["food"]["closing"], 62, "March food 60 + 20 - 18")


# --- Storage ------------------------------------------------------------------------

func _test_storage() -> void:
	var town := Town.make_opening()
	town.stocks["food"] = 149
	var record := _sim(town, {}, _mods())
	var food: Dictionary = record["storage"]["food"]
	_eq([food["before_cap"], food["capacity"], food["lost"], record["ledger"]["food"]["closing"]], [151, 150, 1, 150], "1 food above the store is lost")
	_eq(record["ledger"]["food"]["overflow_lost"], 1, "the loss is in the ledger")
	_eq(record["storage_lost"], 1, "the month's total loss")
	_check(Rules.describe_warnings(record).any(func(line: String) -> bool: return line.contains("stores are full")), "a full store is reported")
	var summary := Rules.summarize(record, town.fixture_inputs)
	_eq([summary["storage"]["food"]["lost"], summary["stocks"]["food"]["overflow"]], [1, 1], "the forecast view quantifies the loss")
	# The month's production can pay this month's work before closing.
	var used := _sim(town, {"commission_kind": "quarry", "commission_workers": 4}, _mods())
	_eq([used["commission"]["work_done"], used["storage"]["food"]["lost"], used["ledger"]["food"]["closing"]], [4, 0, 147],
		"4 food of work is paid from the month's food first; nothing is lost")
	# Never above capacity, every resource.
	town.stocks = {"coin": 40, "food": 150, "stone": 120, "wood": 120}
	var full := _sim(town, {"assign_stone": 10}, _mods())
	for r in Rules.STORED:
		_check(int(full["ledger"][r]["closing"]) <= int(full["storage"][r]["capacity"]), "%s closes within its store" % r)
		_eq(int(full["ledger"][r]["closing"]) + int(full["storage"][r]["lost"]), int(full["storage"][r]["before_cap"]), "%s loss adds up" % r)
	# A stock above capacity is not a valid opening (no silent over-cap).
	var over := Town.make_opening()
	over.stocks["wood"] = 121
	_check(not over.validate().is_empty(), "an opening above storage is refused")
	# Coin has no cap.
	var rich := Town.make_opening()
	rich.stocks["coin"] = 5000000
	var coin := _sim(rich, {}, _mods())
	_eq(coin["ledger"]["coin"]["closing"], 5000000 + int(coin["tax"]["income"]), "Coin is never capped")
	# Stores count from the month after they finish.
	var built := Town.make_opening()
	built.month = 3
	built.next_project_seq = 3
	built.buildings["granary"] = 1
	built.buildings["stockyard"] = 1
	_eq(built.storage_capacity(), {"food": 300, "stone": 220, "wood": 220}, "a Granary adds 150 food, a Stockyard 100 stone and wood")


func _test_no_spoilage_or_maintenance() -> void:
	var town := Town.make_opening()
	town.stocks["food"] = 100
	var idle := _sim(town, {"assign_food": 0}, _mods())
	var e: Dictionary = idle["ledger"]["food"]
	_eq(e["closing"], 100 - int(e["household_topup"]), "food falls only by what households eat (no spoilage)")
	var plain := Town.make_opening()
	plain.month = 5
	plain.next_project_seq = 4
	var stores := plain.duplicate_state()
	stores.buildings["granary"] = 2
	stores.buildings["stockyard"] = 1
	var a := _sim(plain, {}, _mods())
	var b := _sim(stores, {}, _mods())
	for r in Rules.RESOURCE_IDS:
		_eq(b["ledger"][r]["closing"], a["ledger"][r]["closing"], "%s: finished stores cost nothing to keep (no maintenance)" % r)


# --- Costs and kinds ------------------------------------------------------------------

func _test_costs() -> void:
	var inputs := Town.default_inputs()
	var farm0 := Rules.cost_at(inputs, "farm", 0)
	var farm1 := Rules.cost_at(inputs, "farm", 1)
	var farm5 := Rules.cost_at(inputs, "farm", 5)
	_eq([farm0["upfront"]["coin"], farm0["upfront"]["stone"], farm0["upfront"]["wood"], farm0["work_units"]], [10, 2, 6, 8], "the first Farm")
	_eq([farm1["upfront"]["coin"], farm1["upfront"]["stone"], farm1["upfront"]["wood"], farm1["work_units"]], [12, 3, 8, 10], "the second Farm: +20 %")
	_eq([farm5["upfront"]["coin"], farm5["upfront"]["stone"], farm5["upfront"]["wood"], farm5["work_units"]], [20, 4, 12, 16], "the sixth Farm: double")
	var granary2 := Rules.cost_at(inputs, "granary", 2)
	_eq([granary2["upfront"]["coin"], granary2["upfront"]["stone"], granary2["upfront"]["wood"], granary2["work_units"],
		granary2["progress_cost"]["stone"], granary2["progress_cost"]["wood"]], [12, 9, 12, 12, 12, 12], "the third Granary: +50 %")
	for kind in Rules.PROJECT_KIND_IDS:
		var previous := 0
		for tier in 12:
			var cost := Rules.cost_at(inputs, kind, tier)
			var total := 0
			for r in Rules.RESOURCE_IDS:
				total += int(cost["total"][r])
			_check(total >= previous, "%s tier %d costs at least the previous tier" % [kind, tier])
			previous = total
	# A commission locks its tier and work units; the next one of its kind costs more.
	var town := Town.make_opening()
	var record := _sim(town, {"commission_kind": "farm", "commission_workers": 4}, _mods())
	var carried: Dictionary = record["projects_after"][0]
	_eq([carried["tier"], carried["work_units"], carried["progress"]], [0, 8, 4], "Farm #1 locked at tier 0, 8 units, 4 done")
	var next := town.duplicate_state()
	next.month = 2
	next.next_project_seq = 2
	next.projects = [carried]
	next.stocks = {"coin": 60, "food": 60, "stone": 24, "wood": 30}
	next.assignments = {"food": 10, "stone": 2, "wood": 0}
	_eq(Rules.next_cost(next.to_opening(), next.fixture_inputs, "farm")["tier"], 1, "an open Farm counts: the next is tier 1")
	_check(next.validate().is_empty(), "the locked project is a valid opening: %s" % [next.validate()])
	var tampered := next.duplicate_state()
	tampered.projects[0]["work_units"] = 5
	_check(not tampered.validate().is_empty(), "work units that do not match the locked tier are refused")
	# Eligibility uses the opening stock at the tier's cost.
	var poor := Town.make_opening()
	poor.stocks["coin"] = 9
	_check(not Rules.commission_blockers(poor.to_opening(), poor.fixture_inputs, "farm").is_empty(), "9 Coin cannot start a Farm")
	poor.stocks["coin"] = 10
	_check(Rules.commission_blockers(poor.to_opening(), poor.fixture_inputs, "farm").is_empty(), "10 Coin can")


func _test_logging_camp() -> void:
	var town := Town.make_opening()
	town.month = 3
	town.next_project_seq = 2
	town.projects = [{"commissioned_month": 1, "id": "project_000001", "kind": "logging_camp", "priority": "normal", "progress": 4, "tier": 0,
		"work_units": 8, "workers": 4}]
	_check(town.validate().is_empty(), "a logging camp under way: %s" % [town.validate()])
	var record := _sim(town, {}, _mods())
	_eq([record["projects"][0]["status"], record["buildings_after"]["logging_camp"], record["capacity_next"]["wood"]], ["completed", 1, 45],
		"the logging camp finishes: 45 wood places from next month")
	_eq(record["workforce"]["capacity"]["wood"], 40, "this month still has 40")
	_eq(record["ledger"]["food"]["project_work_paid"], 4, "its work costs food")


func _test_housing() -> void:
	var town := Town.make_opening()
	var welcoming := _sim(town, {}, _mods(0, "normal", "welcoming"))
	_eq([welcoming["housing"]["openings"], welcoming["housing"]["desired"], welcoming["housing"]["built"]], [6, 2, 2], "Welcoming: two homes")
	_eq(welcoming["migration"]["immigrants"], 6, "six newcomers into the new homes")
	var controlled := _sim(town, {}, _mods())
	_eq([controlled["housing"]["openings"], controlled["housing"]["desired"], controlled["housing"]["built"], controlled["migration"]["immigrants"]],
		[3, 1, 1, 3], "Controlled: one home, three newcomers")
	var closed := _sim(town, {}, _mods(0, "normal", "closed"))
	_eq([closed["housing"]["desired"], closed["housing"]["built"], closed["migration"]["immigrants"]], [0, 0, 0], "Closed: no homes for nobody")
	var crowded := Town.make_opening()
	crowded.population = {"adults": 28, "children": 10, "elderly": 6}
	var repair := _sim(crowded, {}, _mods(0, "normal", "closed"))
	_eq([repair["housing"]["desired"], repair["housing"]["built"]], [1, 1], "Closed repairs overcrowding")
	var many := Town.make_opening()
	many.population = {"adults": 40, "children": 10, "elderly": 6}
	many.stocks = {"coin": 40, "food": 150, "stone": 60, "wood": 100}
	var capped := _sim(many, {}, _mods(0, "normal", "welcoming"))
	_eq([capped["housing"]["desired"], capped["housing"]["built"]], [2, 2], "never more than two homes a month")
	var busy := _sim(town, {"assign_food": 20, "assign_wood": 2}, _mods(0, "normal", "welcoming"))
	_eq([busy["housing"]["desired"], busy["housing"]["built"], busy["housing"]["limited_by"]], [2, 0, ["workers"]],
		"homes need healthy free adults (none left)")


# --- Cover for the sick -------------------------------------------------------------

func _crowd() -> Variant:
	var town := Town.make_opening()
	town.population = {"adults": 40, "children": 12, "elderly": 8}
	town.housing_units = 15
	town.assignments = {"food": 30, "stone": 0, "wood": 6}
	return town


func _test_cover() -> void:
	var town: Variant = _crowd()
	_check(town.validate().is_empty(), "30 food workers, 6 wood, 4 free")
	var sick := _sim(town, {}, _mods(10, "normal", "closed"))
	_eq([sick["workforce"]["sick"], sick["workforce"]["effective"]["food"], sick["cover"]["pool"]], [4, 27, 4],
		"4 sick: 3 of the 30 food workers, 4 healthy free adults")
	var covered := _sim(town, {"cover_food": 3}, _mods(10, "normal", "closed"))
	_eq([covered["workforce"]["effective"]["food"], covered["workforce"]["output"]["food"], covered["cover"]["applied"]], [30, 60, 3],
		"30 slots, 3 sick, 3 covered: 30 working, never more")
	_eq(covered["workforce"]["assigned"]["food"], 30, "standing assignments are unchanged")
	var asked := _sim(town, {"cover_food": 10, "cover_wood": 6}, _mods(10, "normal", "closed"))
	var roles := {}
	for role in asked["cover"]["roles"]:
		roles[role["id"]] = role
	_eq([roles["food"]["applied"], roles["wood"]["applied"], asked["cover"]["unused"]], [3, 1, 12],
		"cover never exceeds the sick of a role; the rest returns to idle")
	_eq(asked["workforce"]["effective"]["food"], 30, "no over-cap staffing")
	var conserved := Replay.record_problems(asked)
	_check(conserved.is_empty(), "labor, cover and tax identities hold: %s" % [conserved])
	_eq(asked["workforce"]["idle"], 0, "the cover came from the free adults (no double count)")
	# Healthy free adults left after cover still build homes.
	var homes := Town.make_opening()
	var housing := _sim(homes, {"cover_food": 1}, _mods(10, "normal", "controlled"))
	_check(int(housing["housing"]["workers_available"]) == int(housing["cover"]["pool"]) - int(housing["cover"]["applied"]),
		"homes get exactly the healthy free adults left after cover")
	# Without an epidemic there is nothing to cover.
	var healthy := _sim(town, {"cover_food": 5}, _mods(0, "normal", "closed"))
	_eq([healthy["cover"]["applied"], healthy["workforce"]["effective"]["food"]], [0, 30], "no sickness, no cover applied")
	# Projects can be covered too.
	var builder := Town.make_opening()
	builder.month = 3
	builder.next_project_seq = 2
	builder.projects = [{"commissioned_month": 1, "id": "project_000001", "kind": "farm", "priority": "normal", "progress": 0, "tier": 0,
		"work_units": 8, "workers": 4}]
	builder.assignments = {"food": 10, "stone": 2, "wood": 4}
	var site := _sim(builder, {"project_000001_cover": 4}, _mods(30, "normal", "closed"))
	var project: Dictionary = site["projects"][0]
	var share := 0
	for role in site["cover"]["roles"]:
		if role["id"] == "project_000001":
			share = role["absent"]
	_eq(project["work_done"], 4 - share + mini(share, int(site["cover"]["pool"])), "covered project workers do the project's work")


func _test_commission_cover() -> void:
	var slot := Slot.open_p12("harvest", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	_check(plan != null and plan.apply_edits({"commission_kind": "farm", "commission_workers": 4}, errors), "the challenge can start a Farm")
	var record := Month.simulate(slot, plan.freeze(), errors)
	var sick_new := 0
	for role in record["cover"]["roles"]:
		if role["id"] == "commission":
			sick_new = role["absent"]
	_eq(sick_new, 1, "one of the new Farm's 4 workers is sick in its own month")
	_check(plan.apply_edits({"commission_cover": 1}, errors), "the same-month commission can be covered")
	var covered := Month.simulate(slot, plan.freeze(), errors)
	_eq([covered["cover"]["by_role"]["commission"], covered["commission"]["work_done"]], [1, 4], "covered: 4 work units in its first month")


# --- Taxes ----------------------------------------------------------------------------

func _test_taxes() -> void:
	var town := Town.make_opening()
	var normal := _sim(town, {}, _mods())
	_eq([normal["tax"]["working"], normal["tax"]["resting"], normal["tax"]["sick"], normal["tax"]["income"]], [19, 5, 0, 4],
		"Normal: 16 on jobs + 3 building a home work, 5 do not: (19 x 20 + 5 x 5) / 100 = 4 Coin")
	_eq(normal["ledger"]["coin"]["closing"], 44, "taxes are the only Coin (no flat income)")
	var rates := {"very_low": 1, "low": 2, "normal": 4, "high": 6, "very_high": 8}
	for stance in rates:
		var month := _sim(town, {}, _mods(0, stance))
		_eq(month["tax"]["income"], rates[stance], "%s taxes from the same work" % stance)
	var crowd: Variant = _crowd()
	var sick := _sim(crowd, {}, _mods(10, "normal", "closed"))
	_eq([sick["tax"]["working"], sick["tax"]["resting"], sick["tax"]["sick"], sick["tax"]["income"]], [32, 4, 4, 6],
		"the sick pay nothing: (32 x 20 + 4 x 5) / 100 = 6")
	var covered := _sim(crowd, {"cover_food": 3, "cover_wood": 1}, _mods(10, "normal", "closed"))
	_eq([covered["tax"]["working"], covered["tax"]["resting"], covered["tax"]["income"]], [36, 0, 7], "cover workers are counted once, as working")
	var stalled := Town.make_opening()
	stalled.month = 3
	stalled.next_project_seq = 2
	stalled.stocks["wood"] = 0
	stalled.projects = [{"commissioned_month": 1, "id": "project_000001", "kind": "farm", "priority": "low", "progress": 0, "tier": 0,
		"work_units": 8, "workers": 4}]
	var waiting := _sim(stalled, {"assign_wood": 0}, _mods(0, "normal", "closed"))
	_eq([waiting["projects"][0]["work_done"], waiting["tax"]["working"]], [0, 12], "stalled project workers do not count as working")


# --- Politics -------------------------------------------------------------------------

func _calm_record() -> Dictionary:
	return {"needs": {"food": {"diverted_by_override": 0, "required": 18, "supplied": 18, "unmet": 0},
		"heating": {"diverted_by_override": 0, "required": 4, "supplied": 4, "unmet": 0}},
		"migration": {"hardship_streak_before": 0, "overcrowded_by": 0, "total_before": 40}}


func _test_politics() -> void:
	var calm := _calm_record()
	var eligible := Policy.open_eligibility(15002)
	for pair in [["high", 36, 10, 0], ["very_high", 48, 20, 2], ["normal", 24, 0, 0], ["low", 12, 0, 0]]:
		var stance: String = pair[0]
		var memory := {"rationing": {"expectation": 0, "shock": 0}, "taxation": {"expectation": pair[1], "shock": 0}}
		var stances := _stances(stance)
		var record := Policy.transition(stances, eligible, memory, stances, 15002)
		_eq(record["grievance"], 0, "%s: expectations have adapted (no P9 grievance)" % stance)
		var month := Tax.project_politics({"legitimacy": 60, "unrest": 0}, calm, record)
		_eq([month["target"], month["tax_burden"], month["tax_erosion"]], [pair[2], pair[2], pair[3]], "%s: the persistent burden stays" % stance)
		_eq(month["legitimacy_after"], 61 - int(pair[3]), "%s: Legitimacy +1 for a supplied month, minus the erosion" % stance)
		_eq(month["risk_bp"], 0, "%s alone never risks an overthrow" % stance)
	# The burden keeps Unrest up month after month even with adapted expectations.
	var memory := {"rationing": {"expectation": 0, "shock": 0}, "taxation": {"expectation": 48, "shock": 0}}
	var values := {"legitimacy": 50, "unrest": 0}
	for i in 24:
		var record := Policy.transition(_stances("very_high"), eligible, memory, _stances("very_high"), 15002)
		var month := Tax.project_politics(values, calm, record)
		values = Politics.values_after(month)
		memory = Policy.memory_after(record)
	_eq(values, {"legitimacy": 26, "unrest": 20}, "two years of Very high: Unrest 20 and Legitimacy eroded by 1 a month net of the +1 (50 - 24)")
	# Shortages add their own pressure on top; still zero risk below 80.
	var hungry := _calm_record()
	hungry["needs"]["food"]["supplied"] = 9
	hungry["needs"]["food"]["unmet"] = 9
	var high := Policy.transition(_stances("high"), eligible, {"rationing": {"expectation": 0, "shock": 0}, "taxation": {"expectation": 36, "shock": 0}},
		_stances("high"), 15002)
	# Unrest 10 is all High burden: nothing is remembered as hardship.
	var month := Tax.project_politics({"legitimacy": 60, "unrest": 10}, hungry, high)
	_eq([month["target"], month["unrest_after"]], [60, 20], "half the food short (50) plus the High burden (10) gives target 60")
	var breakdown := Tax.breakdown({"legitimacy": 60, "unrest": 10}, hungry, high)
	_eq([breakdown["hardship_target"], breakdown["burden"], breakdown["target"], breakdown["linger"]], [50, 10, 60, 0], "the pieces are shown apart")
	# Unrest 30 under High: 20 is remembered hardship, linger 12 on a fresh shortage.
	month = Tax.project_politics({"legitimacy": 60, "unrest": 30}, hungry, high)
	_eq([month["need_pressure"], month["target"], month["unrest_after"]], [12, 72, 40], "a shortage after hardship starts from the lingering 12")
	# Lasting need: +5 per earlier consecutive hardship month (max 40), only while food or heating is short.
	var normal := Policy.transition(_stances("normal"), eligible, {"rationing": {"expectation": 0, "shock": 0},
		"taxation": {"expectation": 24, "shock": 0}}, _stances("normal"), 15002)
	hungry["migration"]["hardship_streak_before"] = 3
	month = Tax.project_politics({"legitimacy": 60, "unrest": 20}, hungry, normal)
	# P7: 50 x (100 + 15 x 3) % = 72.5 -> 73, plus need 15 (above the linger 12) = 88.
	_eq([month["need_pressure"], month["target"], month["unrest_after"]], [15, 88, 30], "a third month short adds 15 lasting need")
	_eq([Tax.breakdown({"legitimacy": 60, "unrest": 20}, hungry, normal)["need"], Tax.breakdown({"legitimacy": 60, "unrest": 20}, hungry, normal)["target"]],
		[15, 88], "the need is part of the shown hardship")
	hungry["migration"]["hardship_streak_before"] = 20
	_eq(Tax.need_pressure(hungry), 40, "the lasting need is capped at 40")
	var crowded := _calm_record()
	crowded["migration"]["hardship_streak_before"] = 6
	_eq(Tax.need_pressure(crowded), 0, "no lasting need while food and heating are met")
	# Lingering hardship: a fully supplied month does not reset it, recovery is gradual.
	values = {"legitimacy": 40, "unrest": 90}
	var trail := []
	for i in 12:
		month = Tax.project_politics(values, calm, normal)
		values = Politics.values_after(month)
		trail.append(values["unrest"])
	_eq(trail, [84, 78, 72, 66, 60, 54, 48, 42, 36, 30, 24, 18], "supplied months after hardship: Unrest falls by 6 a month, never at once")
	_eq(Tax.project_politics(values, calm, normal)["target"], 10, "a supplied month's target is the linger (60 % of 18)")
	for i in 24:
		values = Politics.values_after(Tax.project_politics(values, calm, normal))
	_eq(values["unrest"], 0, "full supply ends the memory")
	_eq(Tax.project_politics({"legitimacy": 40, "unrest": 0}, calm, normal)["target"], 0, "a supplied town that never had hardship gets nothing")
	# Proportional: a small shortage leaves a small memory, far below the danger band.
	var short := _calm_record()
	short["needs"]["food"]["supplied"] = 17
	short["needs"]["food"]["unmet"] = 1
	values = {"legitimacy": 40, "unrest": 0}
	var peak := 0
	for i in 36:
		month = Tax.project_politics(values, short if i % 2 == 0 else calm, normal)
		values = Politics.values_after(month)
		peak = maxi(peak, int(values["unrest"]))
		_eq(month["risk_bp"], 0, "small shortages never risk an overthrow (month %d)" % i)
	_eq(peak <= 15, true, "a recurring 1-in-18 food shortage keeps Unrest small (peak %d)" % peak)
	var big: int = Tax.project_politics({"legitimacy": 40, "unrest": 0}, hungry, normal)["target"]
	_eq(Tax.project_politics({"legitimacy": 40, "unrest": 0}, short, normal)["target"] < big, true, "a smaller shortage gives a smaller target")
	_eq([Politics.risk_bp(79, 0), Politics.risk_bp(80, 0) > 0], [0, true], "the safe band below 80 is absolute")


# --- Crises ---------------------------------------------------------------------------

func _test_crises() -> void:
	_eq([CrisisRules.base_chance_bp(0), CrisisRules.base_chance_bp(12), CrisisRules.base_chance_bp(60), CrisisRules.base_chance_bp(84)],
		[40, 148, 1540, 2812], "base chance rises with world pressure")
	_eq(CrisisRules.chance_bp("drought", 60, "summer", 0), 3080, "summer drought at pressure 60")
	_eq(CrisisRules.chance_bp("drought", 200, "summer", 50), 6000, "capped at 60 %")
	_eq([CrisisRules.severity_for(60, 3599), CrisisRules.severity_for(60, 3600), CrisisRules.severity_for(60, 5099), CrisisRules.severity_for(60, 5100)],
		["extreme", "severe", "severe", "moderate"], "severity thresholds at pressure 60")
	_eq([CrisisRules.severity_for(0, 1499), CrisisRules.severity_for(0, 1500)], ["severe", "moderate"], "even year one can be severe, rarely")
	_eq([CrisisRules.duration_range("drought", 60), CrisisRules.duration_range("epidemic", 0), CrisisRules.duration_range("storms", 120)],
		[[4, 9], [2, 4], [5, 11]], "durations lengthen with pressure (low at most +2, high at most +6)")
	_eq(CrisisRules.duration_range("epidemic", CrisisRules.pressure(15002 + 43)), [2, 6], "the Sick harvest's three months fit its range")
	_eq([CrisisRules.effect_pct("drought", "extreme", 0), CrisisRules.effect_pct("storms", "extreme", 35), CrisisRules.effect_pct("epidemic", "extreme", 59)],
		[30, 25, 30], "extreme effects before the harsh years")
	_eq([CrisisRules.effect_pct("drought", "moderate", 36), CrisisRules.effect_pct("drought", "severe", 60), CrisisRules.effect_pct("drought", "extreme", 72),
		CrisisRules.effect_pct("drought", "extreme", 240)], [62, 30, 10, 10], "drought harshens by start pressure in years 4..7, then holds")
	_eq([CrisisRules.effect_pct("storms", "moderate", 72), CrisisRules.effect_pct("storms", "severe", 72), CrisisRules.effect_pct("storms", "extreme", 48)],
		[48, 20, 17], "storms harshen by start pressure")
	_eq([CrisisRules.effect_pct("epidemic", "extreme", 43), CrisisRules.effect_pct("epidemic", "severe", 72), CrisisRules.effect_pct("epidemic", "extreme", 120),
		CrisisRules.effect_pct("epidemic", "moderate", 500)], [30, 28, 50, 25], "epidemics keep more adults sick late; the Sick harvest stays 30 %")
	var late_drought := {"duration": 5, "high": 9, "kind": "drought", "low": 4, "severity": "severe", "started": 15002 + 60}
	_eq(CrisisRules.modifiers({"food_output_pct": 100, "heating_need_pct": 100}, [late_drought])["food_crisis_pct"], 30,
		"the effect is fixed by the crisis's start pressure")
	_eq(CrisisRules.views([late_drought], 15002 + 63)[0]["effect_pct"], 30, "and shown as such for the whole crisis")
	var previous := -1
	for p in range(0, 121, 6):
		var chance := CrisisRules.base_chance_bp(p)
		_check(chance > previous, "the chance never falls (pressure %d)" % p)
		previous = chance
	# One generation draws exactly the nine bounded values.
	var town := Town.make_opening()
	var events := RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	var skipped := events.duplicate_rng()
	var turn := CrisisRules.transition([], 15002 + 60, town, events, true)
	CrisisRules.skip_generation(skipped)
	_check(events.equals(skipped), "a transition consumes exactly one generation of draws")
	_eq((turn["record"]["generation"] as Array).size(), 3, "one entry per kind")
	var off := RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	_eq(CrisisRules.transition([], 15002 + 60, town, off, false)["crises"], [], "a scenario without new crises opens none")
	# Over the years crises come more often (same stream, the real transition).
	var counts := [0, 0, 0, 0, 0, 0, 0, 0]
	var stream := RngScript.from_seed(CrisisRules.EVENT_SEED, CrisisRules.EVENT_STREAM)
	var active: Array = []
	for m in 96:
		var step := CrisisRules.transition(active, 15002 + m, town, stream, true)
		for entry in step["record"]["generation"]:
			if entry["spawned"]:
				counts[m / 12] += 1
		active = step["crises"]
	_check(counts[0] + counts[1] < counts[4] + counts[5] + counts[6] + counts[7], "years 5-8 bring more crises than years 1-2 (%s)" % [counts])
	# P8 crises are unchanged.
	_eq([OldCrises.EFFECT_PCT["drought"]["moderate"], OldCrises.CHANCE_CAP_BP, OldCrises.EVENT_STREAM], [80, 6000, 8], "P8 crises untouched")


# --- Score ----------------------------------------------------------------------------

## shortfall: food short by that much; homes: housing units (default enough).
@warning_ignore("integer_division")
func _score_record(population: int, worked: int, shortfall := 0, homes := -1) -> Dictionary:
	return {"opening": {"housing_units": (population + 3) / 4 if homes < 0 else homes,
			"population": {"adults": population, "children": 0, "elderly": 0}},
		"housing": {"residents_per_unit": 4},
		"needs": {"food": {"required": 30, "supplied": 30 - shortfall}, "heating": {"required": 5, "supplied": 5}},
		"workforce": {"effective": {"food": worked, "stone": 0, "wood": 0}}}


func _test_score() -> void:
	_eq(ScoreRules.max_total(), 1880, "a run can score at most 1,880 (18 LP)")
	var block := ScoreRules.empty_block()
	var points := []
	for pair in [[60, 30], [60, 30], [60, 30], [40, 30], [80, 30], [80, 30], [80, 30], [40, 10], [80, 30], [80, 30], [80, 30]]:
		var s := ScoreRules.step(block, _score_record(pair[0], pair[1]), true)
		points.append(s["points"])
		block = s["block"]
	_eq(points, [0, 0, 50, 0, 0, 0, 40, 0, 0, 0, 0], "milestones need three sustained months and pay once (cycling pays nothing)")
	_eq(block["claimed"], ["pop_50", "pop_75", "work_24"], "claimed once each")
	var overthrown := ScoreRules.step(block, _score_record(1000, 400), false)
	_eq([overthrown["points"], JSON.stringify(overthrown["block"]) == JSON.stringify(block)], [0, true], "an overthrown month scores and claims nothing")
	_eq([ScoreRules.year_points(12), ScoreRules.year_points(24), ScoreRules.year_points(144), ScoreRules.year_points(156), ScoreRules.year_points(13)],
		[100, 90, 10, 0, 0], "diminishing, bounded survival rewards")
	var survival := 0
	for n in range(1, 400):
		survival += ScoreRules.year_points(n)
	_eq(survival, 590, "idling forever earns 590 survival points at most")
	# Hardship: a shortage month enters the windows as 0, so the old month-3
	# claim (50 = pop_50 30 + work_24 20) waits for three supplied months.
	_check(not ScoreRules.supplied_of(_score_record(60, 30, 1)), "one Food short is not fully supplied")
	_check(not ScoreRules.supplied_of(_score_record(60, 30, 0, 14)), "60 residents in 14 homes (56 places) is overcrowded")
	_check(ScoreRules.supplied_of(_score_record(60, 30)), "needs met in 15 homes is fully supplied")
	block = ScoreRules.empty_block()
	points = []
	for shortfall in [0, 0, 10, 0, 0, 0]:
		var s := ScoreRules.step(block, _score_record(60, 30, shortfall), true)
		points.append(s["points"])
		block = s["block"]
	_eq(points, [0, 0, 0, 0, 0, 50], "a shortage restarts the three-month streak")
	_eq([block["survived"], block["supplied"]], [6, 5], "the hardship month still counts as survived")
	var hard := ScoreRules.step(block, _score_record(1000, 400, 0, 10), true)
	_eq([hard["points"], hard["block"]["claimed"], hard["block"]["population_window"]], [0, block["claimed"], [60, 0]],
		"an overcrowded month claims nothing, keeps earned claims and zeroes the window")
	# Year payouts count fully supplied months: 11 supplied, 1 short, 1 supplied
	# pays year 1 (100) on the 13th survived month. 40 residents / 10 workers stay
	# below every milestone.
	block = ScoreRules.empty_block()
	points = []
	for i in 13:
		var s := ScoreRules.step(block, _score_record(40, 10, 5 if i == 11 else 0), true)
		points.append(s["points"])
		block = s["block"]
	_eq(points, [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 100], "the year pays on the 12th fully supplied month")
	_eq([block["survived"], block["supplied"]], [13, 12], "13 survived, 12 fully supplied")
	_eq(ScoreRules.estimate(block, _score_record(40, 10))["next_year_in"], 11, "the next year needs 11 more supplied months")
	var invalid := block.duplicate(true)
	invalid["supplied"] = 14
	_check(not ScoreRules.validate_block(invalid).is_empty(), "more supplied than survived months is refused")
	# Nominal empty places never count: the worked figure is effective staff.
	var town: Variant = _crowd()
	var sick := _sim(town, {}, _mods(10, "normal", "closed"))
	_eq(ScoreRules.worked_of(sick), 32, "only the healthy staff who work count (27 + 5)")


# --- Plan, month and runs -------------------------------------------------------------

func _test_plan_rules() -> void:
	var slot := Slot.open_p12("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot, errors)
	_check(plan is PlanScript, "the P12 plan opens")
	_check(not plan.apply_edits({"cover_food": 11}, errors), "cover above the assigned workers is refused")
	errors.clear()
	_check(plan.apply_edits({"cover_food": 2}, errors), "cover within the assignment is accepted")
	_eq(plan.get_covers()["food"], 2, "the request is planned")
	_check(plan.reset_subpage("cover", errors) and plan.get_covers()["food"] == 0, "Reset cover")
	_eq(plan.commission_options().size(), 5, "five kinds in the catalogue")
	_eq(plan.commission_options()[1]["kind"], "logging_camp", "the logging camp is listed")
	_check(plan.apply_edits({"commission_kind": "logging_camp", "commission_workers": 3}, errors), "a logging camp can be planned")
	_eq(plan.get_pending_commission()["label"], "New Logging camp", "with its label")
	var baseline: Variant = plan.get_values()
	_eq([baseline["cover_food"], baseline["commission_cover"]], [0, 0], "cover starts at 0 every month")


func _test_month_parity() -> void:
	var lines := PackedStringArray()
	var errors: Array[String] = []
	var slot: Variant = Slot.open_p12("normal", 0, 1, Legacy.empty_ranks())
	for i in 6:
		var plan: Variant = Strategy.plan_for("adaptive", slot)
		var next: Variant = Replay.seal(slot, plan, null, lines, errors)
		_check(next != null, "adaptive month %d seals with forecast = Seal: %s" % [i + 1, errors])
		if next == null:
			return
		_eq([next.rng.get_draw_count() >= slot.rng.get_draw_count() + 1, next.events.get_draw_count() >= slot.events.get_draw_count() + 9], [true, true],
			"one roll and one crisis generation per Seal")
		slot = next
	_eq(slot.sealed_months(), 6, "six sealed months")
	_check(slot.validate().is_empty(), "the slot stays consistent")
	var first := Replay.replay()
	var second := Replay.replay()
	_check(first["complete"] and second["complete"], "the P12 replay completes: %s" % [first["errors"]])
	_eq(first["sha256"], second["sha256"], "the replay is deterministic")


func _test_long_runs() -> void:
	for name in ["naive", "taxfarm_closed", "adaptive"]:
		var slot: Variant = Slot.open_p12("normal", 0, 1, Strategy.talents_of(name))
		var problems := 0
		var months := 0
		var lost := 0
		for i in 36:
			if slot.is_finished():
				break
			var plan: Variant = Strategy.plan_for(name, slot)
			var step := Month.resolve(slot, plan.freeze())
			if not step.is_ok():
				_check(false, "%s month %d: %s" % [name, i + 1, step.get_errors()])
				break
			var record: Dictionary = step.get_outcome()["record"]
			problems += Replay.record_problems(record).size()
			lost += int(record["storage_lost"])
			slot = step.get_state()
			months += 1
		_eq(problems, 0, "%s: ledger, storage, cover, tax and labor identities hold every month" % name)
		_check(months > 0 and slot.validate().is_empty(), "%s: %d months, slot consistent" % [name, months])
		_check(int(slot.total) <= ScoreRules.max_total(), "%s: the score stays bounded" % name)
		var rows: Array = (slot.chronicle as Array).duplicate(true)
		var supplied := 0
		var hardship_points := 0
		for month in rows:
			supplied += 1 if month["survived"] and month["supplied"] else 0
			hardship_points += 0 if month["supplied"] else int(month["points"])
		_eq([supplied, hardship_points], [int(slot.score["supplied"]), 0], "%s: the supplied counter matches the rows; hardship months score 0" % name)
		_check(int(slot.score["survived"]) >= int(slot.score["supplied"]), "%s: survived months are kept beside the supplied count" % name)
		if not rows.is_empty():
			rows[0]["supplied"] = not rows[0]["supplied"]
			_check(not ScoreRules.validate_rows(rows, slot.folded, slot.score, slot.total).is_empty(),
				"%s: a forged fully supplied flag is refused" % name)


func _test_harvest() -> void:
	var lines := PackedStringArray()
	var errors: Array[String] = []
	var route := Replay.harvest_route(lines, errors)
	_eq([route.get("status", ""), route.get("food", [])], ["complete", [48, 66, 60]], "the verified route: cover 4 sick food workers each month")
	for variant in [["unchanged", {}, [36, 42, 32]], ["reassigned", {"assign_food": 16}, [45, 60, 53]]]:
		var slot: Variant = Slot.open_p12("harvest", 0, 1, Legacy.empty_ranks())
		var food := []
		for i in 3:
			var plan: Variant = Month.open_plan(slot, errors)
			if not (variant[1] as Dictionary).is_empty():
				plan.apply_edits(variant[1], errors)
			var step := Month.resolve(slot, plan.freeze())
			_check(step.is_ok(), "%s month %d seals" % [variant[0], i + 1])
			if not step.is_ok():
				break
			slot = step.get_state()
			food.append(slot.town.stocks["food"])
		_eq([slot.status, food], ["failed", variant[2]], "%s fails: below 55 Food at the end of December" % variant[0])


func _test_isolation() -> void:
	var p11: Variant = OldSlot.open_run("normal", 0, 1, Legacy.empty_ranks())
	_check(not p11.town is Town, "P11 still opens its P4 town")
	_eq([p11.town.fixture_inputs["need_per_100_people"]["food"], p11.town.fixture_inputs["background_flow"]["coin"], p11.town.buildings.keys().size()],
		[30, 3, 2], "the P4 fixture is unchanged (food need 30, flat Coin 3, two kinds)")
	_eq(Array(OldRules.PROJECT_KIND_IDS), ["farm", "quarry"], "P4 kinds unchanged")
	var errors: Array[String] = []
	var bare := {}
	for key in OldRules.LEGACY_MODIFIER_KEYS:
		bare[key] = _mods()[key]
	_check(Rules.validate_modifiers(bare).size() > 0, "P12 refuses the bare P11 key set (no tax rates)")
	var mods := _mods()
	mods["coin_flow_delta"] = 2
	_check(not Rules.validate_modifiers(mods).is_empty(), "P12 refuses a flat Coin delta")
	_check(errors.is_empty(), "no stray errors")
