extends SceneTree
## P9 governing-policy rules: pure, in memory, no storage. Run headless from
## game/.

const Policy := preload("res://domain/p9_policy.gd")
const Slot := preload("res://domain/p9_state.gd")
const P8Slot := preload("res://domain/p8_state.gd")
const Kind := preload("res://app/p9_run_kind.gd")
const P8Kind := preload("res://app/p8_run_kind.gd")
const PolicyPlan := preload("res://domain/p9_plan.gd")
const Crises := preload("res://domain/p8_crises.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Rules := preload("res://domain/p4_rules.gd")
const Town := preload("res://domain/p4_month_state.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")
const Replay := preload("res://app/p9_replay_diagnostic.gd")
const Snapshot := preload("res://domain/frozen_plan.gd")
const PREPARED := {"assign_food": 5, "policy_rationing": "full", "policy_taxation": "normal"}
const STALLED := {"assign_food": 4, "policy_rationing": "full", "policy_taxation": "very_low"}
const ALTERNATIVE := {"assign_food": 6, "policy_rationing": "full", "policy_taxation": "high"}
## First bounded rolls 0..9999 of the fixed political stream (42, 54).
const POLITICAL_ROLLS := [1783, 3097, 5824]
const MARCH_1250 := 1250 * 12 + 2
const JUNE_1252 := 1252 * 12 + 5
var _checks: int = 0
var _failures: int = 0


func _initialize() -> void:
	_test_catalogue()
	_test_modifier_validation()
	_test_neutral_identity()
	_test_tax_arithmetic()
	_test_rationing()
	_test_immigration()
	_test_shock_and_adaptation()
	_test_cooldown_and_plan()
	_test_openings()
	_test_normal_is_p8()
	_test_governance_routes()
	_test_forecast_draws_nothing()
	_test_seal_sequence()
	_test_replay()
	print("test_p9_rules: %d checks, %d failures" % [_checks, _failures])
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


func _stances(taxation: String, rationing: String, immigration: String) -> Dictionary:
	return {"immigration": immigration, "rationing": rationing, "taxation": taxation}


## Neutral crisis modifiers of a climate.
func _crisis(food_pct: int = 100, heating_pct: int = 100) -> Dictionary:
	return Crises.modifiers({"food_output_pct": food_pct, "heating_need_pct": heating_pct}, [])


func _record(town: Variant, modifiers: Dictionary, choices: Dictionary = {}) -> Dictionary:
	var values := Rules.baseline_choices(town.assignments, town.projects)
	for id in choices:
		values[id] = choices[id]
	var errors: Array[String] = []
	var record := Rules.simulate(town.to_opening(), town.fixture_inputs, Rules.plan_from_choices(values, town.project_ids()), errors, modifiers)
	_check(errors.is_empty() and not record.is_empty(), "simulation succeeds %s" % [errors])
	return record


func _test_catalogue() -> void:
	_eq(Policy.FAMILIES, ["taxation", "rationing", "immigration"] as Array[String], "three policy families")
	_eq([Policy.STANCES.taxation.size(), Policy.STANCES.rationing.size(), Policy.STANCES.immigration.size()], [5, 3, 3], "five, three and three stances")
	_eq(Policy.DEFAULTS, {"immigration": "controlled", "rationing": "full", "taxation": "normal"}, "default stances")
	var coin := []
	var topup := []
	for stance in Policy.STANCES.taxation:
		coin.append(Policy.TAX_COIN[stance])
		topup.append(Policy.TOPUP_PCT[stance])
	_eq([coin, topup], [[1, 2, 3, 5, 7], [80, 90, 100, 110, 120]], "taxation Coin and top-up multipliers")
	_eq([Policy.RATION_PCT.full, Policy.RATION_PCT.cautious, Policy.RATION_PCT.strict], [100, 75, 50], "ration caps")
	_eq([Policy.IMMIGRATION_PCT.closed, Policy.IMMIGRATION_PCT.controlled, Policy.IMMIGRATION_PCT.welcoming], [0, 100, 200], "immigration limits")
	_eq(Policy.default_memory(), {"rationing": {"expectation": 0, "shock": 0}, "taxation": {"expectation": 24, "shock": 0}}, "people expect Normal taxes and Full rations")
	_eq([Policy.choice_id("taxation"), Policy.is_choice("policy_rationing"), Policy.is_choice("policy_labor"), Policy.is_choice("assign_food")],
		["policy_taxation", true, false, false], "policy choice ids")
	_eq(Policy.date_text(JUNE_1252), "June 1252", "date of a month index")
	_check(Policy.validate_stances(Policy.DEFAULTS).is_empty(), "defaults are valid")
	for bad in [{"immigration": "controlled", "rationing": "full", "taxation": "medium"}, {"rationing": "full", "taxation": "normal"},
			{"immigration": "controlled", "rationing": "full", "taxation": 2}]:
		_check(not Policy.validate_stances(bad).is_empty(), "invalid stances rejected %s" % [bad])
	_check(not Policy.validate_memory({"rationing": {"expectation": 25, "shock": 0}, "taxation": {"expectation": 24, "shock": 0}}).is_empty(), "ration expectation beyond Strict rejected")
	_check(not Policy.validate_memory({"rationing": {"expectation": 0, "shock": 0}, "taxation": {"expectation": 24, "shock": 25}}).is_empty(), "shock beyond its cap rejected")
	_check(Policy.validate_eligible(Policy.open_eligibility(100), 100, 100).is_empty(), "opening eligibility valid")
	_check(Policy.validate_eligible({"immigration": 100, "rationing": 100, "taxation": 102}, 100, 100).is_empty(), "a change sealed last month is valid")
	_check(not Policy.validate_eligible({"immigration": 100, "rationing": 100, "taxation": 103}, 100, 100).is_empty(), "eligibility too far ahead rejected")
	_check(not Policy.validate_eligible({"immigration": 99, "rationing": 100, "taxation": 100}, 100, 100).is_empty(), "eligibility before the origin rejected")


func _test_modifier_validation() -> void:
	var neutral := Policy.modifiers(_crisis(), Policy.DEFAULTS)
	_eq(neutral, {"absent_pct": 0, "coin_flow_delta": 0, "food_crisis_pct": 100, "food_output_pct": 100, "heating_need_pct": 100,
		"immigration_pct": 100, "ration_pct": 100, "topup_pct": 100, "wood_output_pct": 100}, "default policies are neutral")
	_check(Rules.validate_modifiers(neutral).is_empty(), "neutral policy modifiers are valid")
	_eq(Policy.modifiers(_crisis(), _stances("very_high", "strict", "closed")).coin_flow_delta, 4, "Very high taxes add 4 to the fixture's 3 Coin")
	_eq(Policy.modifiers(_crisis(), _stances("very_low", "cautious", "welcoming")).coin_flow_delta, -2, "Very low taxes remove 2")
	for change in [["coin_flow_delta", 1.0], ["coin_flow_delta", 1000001], ["topup_pct", 0], ["topup_pct", 1001], ["ration_pct", 101], ["ration_pct", -1],
			["immigration_pct", -1], ["immigration_pct", 1001], ["absent_pct", 101], ["ration_pct", "50"]]:
		var bad := neutral.duplicate()
		bad[change[0]] = change[1]
		_check(not Rules.validate_modifiers(bad).is_empty(), "invalid policy modifiers rejected %s" % [change])
	var extra := neutral.duplicate()
	extra["tithe_pct"] = 100
	_check(not Rules.validate_modifiers(extra).is_empty(), "an extra key is rejected")
	var missing := neutral.duplicate()
	missing.erase("ration_pct")
	_check(not Rules.validate_modifiers(missing).is_empty(), "a missing policy key is rejected")


## Neutral policies reproduce the P8 crisis month (and so P7 and P6) exactly.
func _test_neutral_identity() -> void:
	var town := Town.make_fixture()
	var errors: Array[String] = []
	var climates := [[100, 100], [40, 300], [150, 0], [180, 50]]
	var crises := [[], [{"duration": 4, "high": 6, "kind": "drought", "low": 3, "severity": "severe", "started": 0}],
		[{"duration": 3, "high": 5, "kind": "epidemic", "low": 3, "severity": "moderate", "started": 0}]]
	for month in 36:
		var choices := P4Diagnostic.choices_for_month(town.month, town)
		var plan := Rules.plan_from_choices(choices, town.project_ids())
		var climate: Array = climates[month % climates.size()]
		var crisis := Crises.modifiers({"food_output_pct": climate[0], "heating_need_pct": climate[1]}, crises[month % crises.size()])
		var p8 := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors, crisis)
		var p9 := Rules.simulate(town.to_opening(), town.fixture_inputs, plan, errors, Policy.modifiers(crisis, Policy.DEFAULTS))
		_check(not p8.is_empty(), "crisis month %d" % town.month)
		_eq(Rules.record_text(p9), Rules.record_text(p8), "default policies equal the P8 month %d" % town.month)
		var plan_obj := preload("res://domain/p4_plan.gd").from_baseline(town, errors)
		plan_obj.apply_edits(choices, errors)
		town = preload("res://domain/p4_resolver.gd").resolve(town, plan_obj.freeze()).get_state()
	_check(errors.is_empty(), "identity prefix has no errors %s" % [errors])


func _test_tax_arithmetic() -> void:
	var town := Town.make_fixture()  # 40 people, food need 30 and heating 10 per 100
	var food := []
	var heating := []
	var winter := []
	var coin := []
	for stance in Policy.STANCES.taxation:
		var record := _record(town, Policy.modifiers(_crisis(), _stances(stance, "full", "controlled")))
		food.append(record.needs.food.required)
		heating.append(record.needs.heating.required)
		coin.append([record.ledger.coin.background_flow, record.ledger.coin.background_applied, record.ledger.coin.closing])
		var cold := _record(town, Policy.modifiers(_crisis(100, 200), _stances(stance, "full", "controlled")))
		winter.append(cold.needs.heating.required)
		_eq(record.ledger.food.closing, record.ledger.food.opening + record.ledger.food.production - record.needs.food.supplied,
			"food is conserved at %s taxes" % stance)
		_eq(record.ledger.wood.closing, record.ledger.wood.opening + record.ledger.wood.production - record.needs.heating.supplied - record.ledger.wood.housing_paid,
			"wood is conserved at %s taxes" % stance)
	_eq(food, [10, 11, 12, 14, 15], "food top-up need ceil(1200 x 80..120 % / 100)")
	_eq(heating, [4, 4, 4, 5, 5], "heating need ceil(400 x 100 % x 80..120 % / 10000)")
	_eq(winter, [7, 8, 8, 9, 10], "winter heating need with the multiplier before the single ceiling")
	_eq(coin, [[1, 1, 41], [2, 2, 42], [3, 3, 43], [5, 5, 45], [7, 7, 47]], "monthly Coin 1/2/3/5/7 and nothing else")
	var normal := _record(town, _crisis())
	_eq(Rules.record_text(_record(town, Policy.modifiers(_crisis(), Policy.DEFAULTS))), Rules.record_text(normal), "Normal taxes are exactly the P8 month")


func _test_rationing() -> void:
	var town := Town.make_fixture()  # 60 food + 16 produced; need 12
	var rows := []
	for stance in Policy.STANCES.rationing:
		var modifiers := Policy.modifiers(_crisis(), _stances("normal", stance, "controlled"))
		var record := _record(town, modifiers)
		var effects := Policy.effects(record, _stances("normal", stance, "controlled"), town.fixture_inputs, _crisis())
		rows.append([record.needs.food.required, record.needs.food.supplied, record.needs.food.unmet, effects.food_cap, effects.food_withheld,
			effects.food_physical, record.ledger.food.closing, record.needs.heating.supplied, record.migration.hardship])
	_eq(rows, [[12, 12, 0, 12, 0, 0, 64, 4, false], [12, 9, 3, 9, 3, 0, 67, 4, true], [12, 6, 6, 6, 6, 0, 70, 4, true]],
		"cap 100/75/50 %, the need stays true, withheld food stays in store, wood is never rationed")
	# Very high taxes with Strict rations: 15 needed, 7 given.
	var strict := _record(town, Policy.modifiers(_crisis(), _stances("very_high", "strict", "controlled")))
	_eq([strict.needs.food.required, strict.needs.food.supplied, strict.needs.food.unmet], [15, 7, 8], "Strict cap floors 7.5 to 7")
	# An empty store: the withheld share and the store shortfall are reported apart.
	town.stocks.food = 0
	town.assignments.food = 1
	var empty := _record(town, Policy.modifiers(_crisis(), _stances("normal", "strict", "controlled")))
	var shown := Policy.effects(empty, _stances("normal", "strict", "controlled"), town.fixture_inputs, _crisis())
	_eq([shown.food_required, shown.food_cap, shown.food_supplied, shown.food_withheld, shown.food_physical, shown.food_override, shown.food_unmet],
		[12, 6, 2, 6, 4, 0, 10], "withheld 6, store short 4, unmet 10")
	_eq(Politics.project({"legitimacy": 50, "unrest": 10}, empty).food_unmet, 10, "the whole unmet food reaches politics")
	# Rationing has no direct political effect: equal records give equal politics.
	var full := _record(Town.make_fixture(), Policy.modifiers(_crisis(), Policy.DEFAULTS))
	_eq(Politics.project({"legitimacy": 50, "unrest": 10}, full), Politics.project({"legitimacy": 50, "unrest": 10}, _record(Town.make_fixture(), _crisis())), "no hidden political effect")
	# Over the replay prefix with every override the replay uses: the three shortfalls always add up.
	var walk := Town.make_fixture()
	var errors: Array[String] = []
	var identity := true
	for month in 30:
		var choices := P4Diagnostic.choices_for_month(walk.month, walk)
		var stances := _stances(Policy.STANCES.taxation[month % 5], Policy.STANCES.rationing[month % 3], "controlled")
		var record := _record(walk, Policy.modifiers(_crisis(), stances), choices)
		var effects := Policy.effects(record, stances, walk.fixture_inputs, _crisis())
		identity = identity and effects.food_withheld + effects.food_physical + effects.food_override == effects.food_unmet \
			and effects.food_physical >= 0 and effects.food_supplied <= effects.food_cap \
			and record.ledger.food.closing == record.ledger.food.opening + record.ledger.food.production - record.ledger.food.household_topup \
				- record.ledger.food.project_work_paid - record.ledger.food.project_upfront_paid - record.ledger.food.housing_paid
		var plan := PolicyPlan.from_slot(walk, Policy.DEFAULTS, Policy.open_eligibility(0), 0, errors)
		plan.apply_edits(choices, errors)
		walk = preload("res://domain/p4_resolver.gd").resolve(walk, Kind.split_plan(plan.freeze())[0], Policy.modifiers(_crisis(), stances)).get_state()
	_check(identity and errors.is_empty(), "withheld + store + override = unmet, food conserved, every month %s" % [errors])


func _test_immigration() -> void:
	var rows := []
	for units in [12, 11]:
		var town := Town.make_fixture()
		town.housing_units = units  # 40 people: 8 or 4 spare places
		for stance in Policy.STANCES.immigration:
			var record := _record(town, Policy.modifiers(_crisis(), _stances("normal", "full", stance)))
			rows.append([units, stance, record.migration.immigrants, record.migration.population_after.adults])
	_eq(rows, [[12, "closed", 0, 24], [12, "controlled", 3, 27], [12, "welcoming", 6, 30],
		[11, "closed", 0, 24], [11, "controlled", 3, 27], [11, "welcoming", 4, 28]], "limit 0/3/6, never beyond spare homes")
	# Emigration after hard months is unchanged by any stance.
	var hard := Town.make_fixture()
	hard.month = 3
	hard.hardship_streak = 1
	hard.stocks.food = 0
	hard.assignments.food = 0
	var leaving := []
	for stance in Policy.STANCES.immigration:
		var record := _record(hard, Policy.modifiers(_crisis(), _stances("normal", "full", stance)))
		leaving.append([record.migration.emigrants, record.migration.immigrants])
	_eq(leaving, [[4, 0], [4, 0], [4, 0]], "emigration unaffected")
	# No stone, so no new home: 40 people in 10 homes leave no spare place.
	var full := Town.make_fixture()
	full.stocks.stone = 0
	full.assignments.stone = 0
	var view := Policy.effects(_record(full, Policy.modifiers(_crisis(), _stances("normal", "full", "welcoming"))),
		_stances("normal", "full", "welcoming"), full.fixture_inputs, _crisis())
	_eq([view.immigration_limit, view.spare, view.immigrants], [6, 0, 0], "a full town admits nobody whatever the stance")


func _test_shock_and_adaptation() -> void:
	var raise := Policy.transition(_stances("normal", "full", "controlled"), Policy.open_eligibility(MARCH_1250), Policy.default_memory(),
		_stances("very_high", "full", "controlled"), MARCH_1250)
	_eq([raise.taxation.shock, raise.taxation.gap, raise.taxation.grievance, raise.taxation.expectation_after, raise.taxation.shock_after, raise.grievance],
		[12, 24, 20, 25, 10, 20], "two steps up: shock 12, gap 24 -> 8, grievance 20")
	_eq([raise.changed, raise.eligible_after.taxation, raise.eligible_after.rationing], [["taxation"], MARCH_1250 + 3, MARCH_1250], "only the changed family cools down")
	# Holding Very high: the expectation climbs one twelfth a month and the shock fades by 2.
	var memory := Policy.memory_after(raise)
	var stances := _stances("very_high", "full", "controlled")
	var grievances := [raise.grievance]
	for month in 24:
		var record := Policy.transition(stances, raise.eligible_after, memory, stances, MARCH_1250 + 1 + month)
		grievances.append(record.grievance)
		memory = Policy.memory_after(record)
	_eq(grievances.slice(0, 8), [20, 17, 15, 13, 10, 8, 6, 5], "grievance falls as the shock fades and people adapt")
	_eq([grievances[12], grievances[23], grievances[24]], [4, 0, 0], "two steps are fully absorbed after 24 months")
	_eq(memory.taxation, {"expectation": 48, "shock": 0}, "expectation settles at Very high")
	# One step adapts in twelve months.
	var step := Policy.transition(_stances("normal", "full", "controlled"), Policy.open_eligibility(0), Policy.default_memory(), _stances("high", "full", "controlled"), 0)
	memory = Policy.memory_after(step)
	var gaps := [step.taxation.gap]
	for month in 12:
		var record := Policy.transition(_stances("high", "full", "controlled"), step.eligible_after, memory, _stances("high", "full", "controlled"), month + 1)
		gaps.append(record.taxation.gap)
		memory = Policy.memory_after(record)
	_eq([gaps[0], gaps[6], gaps[12]], [12, 6, 0], "one step: gap 12 shrinks to 0 in twelve months")
	# Shock is capped, larger jumps are worse, improvements remove shock per step.
	var jump := Policy.transition(_stances("very_low", "full", "controlled"), Policy.open_eligibility(0), Policy.default_memory(), _stances("very_high", "full", "controlled"), 0)
	_eq([jump.taxation.shock, jump.taxation.gap, jump.taxation.grievance], [24, 24, 32], "four steps: shock capped at 24")
	var capped := Policy.transition(_stances("high", "full", "controlled"), Policy.open_eligibility(0), {"rationing": {"expectation": 0, "shock": 0}, "taxation": {"expectation": 24, "shock": 20}},
		_stances("very_high", "full", "controlled"), 0)
	_eq(capped.taxation.shock, 24, "shock never exceeds 24")
	var relief := Policy.transition(_stances("very_high", "strict", "controlled"), Policy.open_eligibility(0), Slot.GOVERNANCE_MEMORY, _stances("high", "cautious", "controlled"), 0)
	_eq([relief.taxation.shock, relief.rationing.shock, relief.taxation.grievance, relief.rationing.grievance], [6, 6, 10, 10], "one step back removes 6 shock each")
	var restored := Policy.transition(_stances("very_high", "strict", "controlled"), Policy.open_eligibility(0), Slot.GOVERNANCE_MEMORY, _stances("normal", "full", "controlled"), 0)
	_eq([restored.taxation.shock, restored.rationing.shock, restored.grievance], [0, 0, 0], "restoring what people expect removes the whole shock")
	# Raise then restore after the cooldown: no lingering shock.
	var up := Policy.transition(_stances("normal", "full", "controlled"), Policy.open_eligibility(0), Policy.default_memory(), _stances("high", "full", "controlled"), 0)
	memory = Policy.memory_after(up)
	for month in [1, 2]:
		memory = Policy.memory_after(Policy.transition(_stances("high", "full", "controlled"), up.eligible_after, memory, _stances("high", "full", "controlled"), month))
	var back := Policy.transition(_stances("high", "full", "controlled"), up.eligible_after, memory, _stances("normal", "full", "controlled"), 3)
	_eq([back.taxation.shock, back.taxation.gap, back.grievance, back.taxation.expectation], [0, 0, 0, 27], "restored taxes carry no shock and no gap")
	# Lighter than expected: no grievance and no bonus; people slowly get used to it.
	var lower := Policy.transition(_stances("normal", "full", "controlled"), Policy.open_eligibility(0), Policy.default_memory(), _stances("very_low", "full", "controlled"), 0)
	_eq([lower.taxation.grievance, lower.taxation.expectation_after], [0, 23], "lower taxes: no grievance, expectation drifts down")
	# Rationing has its own memory, independent of taxation.
	var cut := Policy.transition(_stances("normal", "full", "controlled"), Policy.open_eligibility(0), Policy.default_memory(), _stances("normal", "strict", "controlled"), 0)
	_eq([cut.rationing.shock, cut.rationing.gap, cut.rationing.grievance, cut.taxation.grievance], [12, 24, 20, 0], "Full to Strict: grievance 20, taxes untouched")
	# Immigration has no memory and no shock.
	var open := Policy.transition(_stances("normal", "full", "controlled"), Policy.open_eligibility(0), Policy.default_memory(), _stances("normal", "full", "closed"), 0)
	_eq([open.grievance, open.changed, open.has("immigration")], [0, ["immigration"], false], "immigration changes carry no grievance")
	# The grievance only raises the target; Legitimacy and the P7 path stay.
	var town := Town.make_fixture()
	var record := _record(town, _crisis())
	var calm := {"legitimacy": 60, "unrest": 10}
	_eq(Policy.project_politics(calm, record, 0), Politics.project(calm, record), "no grievance is exactly P7")
	var angry := Policy.project_politics(calm, record, 40)
	_eq([angry.target, angry.unrest_after, angry.legitimacy_after, angry.risk_bp], [40, 20, 61, 0], "grievance 40: target 40, Unrest +10, Legitimacy as P7")
	var high := Policy.project_politics({"legitimacy": 30, "unrest": 85}, record, 95)
	_eq([high.target, high.unrest_after, high.legitimacy_after, high.risk_bp], [95, 95, 31, 768], "a high target can bring overthrow risk")
	_eq(Policy.project_politics({"legitimacy": 30, "unrest": 70}, record, 75).risk_bp, 0, "no risk below Unrest 80")
	var breakdown := Policy.breakdown(calm, record, raise)
	_eq([breakdown.hardship_target, breakdown.taxation.grievance, breakdown.rationing.grievance, breakdown.target], [0, 20, 0, 20], "pressure pieces kept apart")


func _test_cooldown_and_plan() -> void:
	var kind := Kind.new("normal")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	_check(plan != null and errors.is_empty(), "plan opens %s" % [errors])
	_eq(plan.get_policies(), Policy.DEFAULTS, "the plan starts from the committed stances")
	_check(plan.pending_changes().is_empty(), "no change before an edit")
	_check(plan.apply_edits({"policy_taxation": "high"}, errors), "taxation is available at the opening")
	var depth: int = plan.get_undo_depth()
	_check(plan.apply_edits({"policy_taxation": "high"}, errors), "repeating the same stance is accepted")
	_eq(plan.get_undo_depth(), depth, "a repeated stance records nothing")
	_check(plan.apply_edits({"policy_taxation": "normal"}, errors) and plan.pending_changes().is_empty(), "reverting to the committed stance clears the change")
	_check(plan.apply_edits({"policy_taxation": "high", "policy_rationing": "cautious", "policy_immigration": "welcoming", "assign_food": 9}, errors),
		"several families and a job change in one transaction")
	_eq(plan.pending_changes().size(), 4, "four pending changes")
	_check(plan.undo() and plan.get_policies() == Policy.DEFAULTS, "Undo reverts the whole transaction")
	for bad in [{"policy_taxation": "medium"}, {"policy_taxation": 3}, {"policy_labor": "free"}, {"policy_rationing": "strict", "assign_food": 999}]:
		var before: Dictionary = plan.get_values()
		_check(not plan.apply_edits(bad, errors), "rejected %s" % [bad])
		_eq(plan.get_values(), before, "a rejected command changes nothing %s" % [bad])
	errors.clear()
	_check(plan.apply_edits({"policy_taxation": "high", "policy_rationing": "cautious"}, errors), "plan two changes")
	_check(plan.reset_subpage(Policy.SUBPAGE, errors) and plan.get_policies() == Policy.DEFAULTS, "Revert policies restores every stance")
	_check(plan.apply_edits({"policy_taxation": "high"}, errors), "plan High taxes")
	plan.reset_all()
	_eq(plan.get_policies(), Policy.DEFAULTS, "Reset All restores the stances too")
	_check(plan.apply_edits({"policy_taxation": "high"}, errors), "plan High taxes again")
	var step: Variant = kind.resolve(slot, plan.freeze())
	_check(step.is_ok(), "the change seals")
	var april: Variant = step.get_state()
	_eq([april.policy.taxation, april.eligible.taxation, april.eligible.rationing, april.eligible.immigration],
		["high", MARCH_1250 + 3, MARCH_1250, MARCH_1250], "sealed in March: taxation next possible in June")
	_eq(april.memory.taxation, {"expectation": 25, "shock": 4}, "memory after the month")
	var next: Variant = kind.open_plan(april, errors)
	errors.clear()
	_check(not next.apply_edits({"policy_taxation": "low"}, errors), "taxation is cooling down in April")
	_eq(errors, ["Taxation can change again from June 1250; it stays High until then."] as Array[String], "the next eligible date is named")
	errors.clear()
	_check(next.apply_edits({"policy_taxation": "high"}, errors), "the committed stance can always be planned")
	_check(not next.apply_edits({"policy_taxation": "low", "policy_rationing": "cautious"}, errors), "a mixed command with a locked family is rejected")
	_eq(next.get_policies().rationing, "full", "atomically: rationing unchanged")
	errors.clear()
	_check(next.apply_edits({"policy_rationing": "cautious"}, errors), "rationing has its own cooldown")
	# A forged frozen plan with a locked change is refused at Seal and by the forecast.
	var forged := Snapshot.create(april.town.run_id, april.town.month, april.town.generation, next.get_values().merged({"policy_taxation": "low"}, true))
	_check(not kind.resolve(april, forged).is_ok(), "Seal re-checks eligibility from the baseline")
	_check(not kind.project(april, forged).is_ok(), "the forecast refuses a locked change")
	var missing := Snapshot.create(april.town.run_id, april.town.month, april.town.generation, Rules.baseline_choices(april.town.assignments, april.town.projects))
	_check(not kind.resolve(april, missing).is_ok(), "a plan without policies is refused")
	# Three Seals later the family is available again.
	var state: Variant = april
	for i in 2:
		state = kind.resolve(state, kind.open_plan(state, errors).freeze()).get_state()
	_eq(Climate.date_label(state.climate()), "June 1250", "June opening")
	var june: Variant = kind.open_plan(state, errors)
	errors.clear()
	_check(june.apply_edits({"policy_taxation": "low"}, errors), "taxation can change again in June %s" % [errors])
	_check(Policy.is_available(state.eligible, "taxation", state.month_index()), "available exactly at the eligible month")
	var views := []
	for family in Policy.FAMILIES:
		var view := Policy.family_view(family, state.policy, june.get_policies(), state.eligible, state.month_index())
		views.append([view.family, view.changing, view.available, view.next_change])
	_eq(views, [["taxation", true, true, MARCH_1250 + 6], ["rationing", false, true, MARCH_1250 + 3], ["immigration", false, true, MARCH_1250 + 3]],
		"each family shows its own state and next change")


func _test_openings() -> void:
	var normal := Slot.establish("normal")
	var p8 := P8Slot.create("normal")
	_eq(normal.town.to_opening(), p8.town.to_opening(), "Normal is the P8 Normal town")
	_eq([normal.calendar, normal.political, normal.rng.to_dict(), normal.events.to_dict(), normal.crises],
		[p8.calendar, p8.political, p8.rng.to_dict(), p8.events.to_dict(), p8.crises], "Normal calendar, values and both streams are P8's")
	_eq([normal.policy, normal.memory, normal.eligible], [Policy.DEFAULTS, Policy.default_memory(), Policy.open_eligibility(MARCH_1250)], "Normal default policies, memory and eligibility")
	_eq([normal.run_id, Climate.date_label(normal.climate())], ["p9-normal", "March 1250"], "Normal identity and date")
	var governance := Slot.establish("governance")
	_eq(Climate.date_label(governance.climate()), "June 1252", "Governance opens in June 1252")
	_eq(Crises.pressure(governance.month_index()), 27, "world pressure 27")
	_eq([governance.political, governance.town.population, governance.town.housing_units],
		[{"legitimacy": 30, "unrest": 85}, {"adults": 20, "children": 12, "elderly": 8}, 12], "Governance values, people and homes")
	_eq([governance.town.stocks, governance.town.assignments],
		[{"coin": 15, "food": 1, "stone": 0, "wood": 0}, {"food": 2, "stone": 4, "wood": 0}], "Governance stores and jobs")
	_eq([governance.policy, governance.memory, governance.eligible],
		[{"immigration": "closed", "rationing": "strict", "taxation": "very_high"}, Slot.GOVERNANCE_MEMORY, Policy.open_eligibility(JUNE_1252)],
		"burdensome policies with fresh shocks, every family changeable at once")
	_check(governance.town.validate().is_empty(), "Governance town is a valid P4 opening")
	_eq(governance.crises, [], "no crisis at the opening")
	_eq([Slot.allows_policy_crises("normal"), Slot.allows_policy_crises("governance")], [true, false], "only the fixture forbids new crises")
	var weather := []
	for month in 6:
		var view := Climate.view(governance.calendar, month + 1)
		weather.append([view.season, view.severity, view.food_pct, view.heating_pct])
	_eq(weather, [["summer", "normal", 125, 0], ["summer", "normal", 125, 0], ["summer", "normal", 125, 0],
		["autumn", "normal", 150, 100], ["autumn", "normal", 150, 100], ["autumn", "normal", 150, 100]], "precommitted summer and autumn")
	var copy: Variant = governance.duplicate_state()
	copy.policy.taxation = "low"
	copy.memory.taxation.shock = 0
	_eq([governance.policy.taxation, governance.memory.taxation.shock], ["very_high", 12], "duplicate_state copies the policy state deeply")


## A P9 Normal settlement that never changes a policy is the P8 Normal settlement.
func _test_normal_is_p8() -> void:
	var p9_kind := Kind.new("normal")
	var p8_kind := P8Kind.new("normal")
	var p9: Variant = p9_kind.make_initial_state()
	var p8: Variant = p8_kind.make_initial_state()
	var errors: Array[String] = []
	var same := true
	for month in 36:
		if p8.objective.status != "active":
			break
		var choices := P4Diagnostic.choices_for_month(p8.town.month, p8.town)
		var plan9: Variant = p9_kind.open_plan(p9, errors)
		var plan8: Variant = p8_kind.open_plan(p8, errors)
		plan9.apply_edits(choices, errors)
		plan8.apply_edits(choices, errors)
		var step9: Variant = p9_kind.resolve(p9, plan9.freeze())
		var step8: Variant = p8_kind.resolve(p8, plan8.freeze())
		same = same and step9.is_ok() and step8.is_ok() \
			and Rules.record_text(step9.get_outcome().record) == Rules.record_text(step8.get_outcome().record)
		p9 = step9.get_state()
		p8 = step8.get_state()
		same = same and _canon(p9.politics) == _canon(p8.politics) and _canon(p9.crisis) == _canon(p8.crisis) \
			and p9.rng.equals(p8.rng) and p9.events.equals(p8.events) and p9.objective == p8.objective
	_check(same and errors.is_empty(), "36 unchanged-policy Normal months equal P8 exactly %s" % [errors])
	_eq([p9.policy, p9.memory, p9.policy_record.grievance], [Policy.DEFAULTS, Policy.default_memory(), 0], "defaults never drift")


## Seals slot with kind; returns [next slot, record].
func _seal(kind: Variant, slot: Variant, edits: Dictionary) -> Array:
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	if not edits.is_empty():
		_check(plan.apply_edits(edits, errors), "edits accepted %s" % [errors])
	var step: Variant = kind.resolve(slot, plan.freeze())
	_check(step.is_ok(), "month resolves %s" % [step.get_errors() if not step.is_ok() else []])
	return [step.get_state(), step.get_outcome().record]


func _test_governance_routes() -> void:
	var kind := Kind.new("governance")
	# Deliberately unchanged: short under Strict rations, very high taxes, both shocks fresh.
	var bad: Variant = kind.make_initial_state()
	var first := _seal(kind, bad, {})
	var june: Dictionary = first[1]
	var opening: Variant = bad
	bad = first[0]
	var shown := Policy.effects(june, opening.policy, opening.town.fixture_inputs, P8Kind.month_modifiers(opening))
	_eq([shown.food_required, shown.food_cap, shown.food_supplied, shown.food_withheld, shown.food_physical, shown.coin, june.ledger.coin.closing],
		[15, 7, 6, 8, 1, 7, 22], "unchanged June: 15 needed, 7 allowed, 6 in store")
	_eq([bad.policy_record.taxation.grievance, bad.policy_record.rationing.grievance, bad.policy_record.grievance], [20, 20, 40], "unchanged June grievance 20 + 20")
	_eq(Policy.breakdown(opening.political, june, bad.policy_record).hardship_target, 60, "hardship target 60 (food 60 %)")
	_eq([bad.politics.food_bp, bad.politics.target, bad.politics.unrest_after, bad.politics.legitimacy_after, bad.politics.risk_bp, bad.politics.roll, bad.politics.overthrown],
		[6000, 100, 95, 30, 775, POLITICAL_ROLLS[0], false], "unchanged June survives a 7.75 % risk")
	_eq(bad.memory, {"rationing": {"expectation": 1, "shock": 10}, "taxation": {"expectation": 25, "shock": 10}}, "people adapt a little; shocks fade")
	var second := _seal(kind, bad, {})
	var before: Variant = bad
	bad = second[0]
	_eq([second[1].needs.food.unmet, bad.politics.amplify_pct, bad.politics.pressure, bad.policy_record.grievance], [10, 115, 7665, 34], "unchanged July")
	_eq(Policy.breakdown(before.political, second[1], bad.policy_record).hardship_target, 77, "July hardship target 77")
	_eq([bad.politics.target, bad.politics.unrest_after, bad.politics.legitimacy_after, bad.politics.risk_bp, bad.politics.roll, bad.politics.overthrown],
		[100, 100, 27, 3988, POLITICAL_ROLLS[1], true], "unchanged July is overthrown")
	_eq(bad.objective, {"met": 0, "status": "overthrown"}, "overthrow ends the attempt")
	_eq(Climate.date_label(bad.climate()), "August 1252", "the attempt ends at the opening of August 1252")
	# Prepared: Normal taxes, Full rations, five on food.
	var slot: Variant = kind.make_initial_state()
	var rows := []
	for i in 3:
		var sealed := _seal(kind, slot, PREPARED if i == 0 else {})
		var record: Dictionary = sealed[1]
		slot = sealed[0]
		rows.append([slot.politics.unrest_after, slot.politics.legitimacy_after, slot.politics.risk_bp, slot.politics.roll, slot.policy_record.grievance,
			record.needs.food.required, record.needs.food.unmet, slot.town.stocks.food, slot.town.stocks.coin, slot.objective.met, slot.objective.status])
	_eq(rows, [
		[79, 31, 0, POLITICAL_ROLLS[0], 0, 12, 0, 1, 18, 1, "active"],
		[73, 32, 0, POLITICAL_ROLLS[1], 0, 12, 0, 1, 21, 2, "active"],
		[67, 33, 0, POLITICAL_ROLLS[2], 0, 12, 0, 1, 24, 3, "complete"],
	], "prepared route: three safe, fully supplied months, treasury 24")
	_eq([slot.eligible, Climate.date_label(slot.climate())], [{"immigration": JUNE_1252, "rationing": JUNE_1252 + 3, "taxation": JUNE_1252 + 3}, "September 1252"],
		"completes at the opening of September 1252")
	var generations := RngScript.from_seed(Crises.EVENT_SEED, Crises.EVENT_STREAM)
	for i in 3:
		Crises.skip_generation(generations)
	_eq([slot.rng.get_draw_count(), slot.events.equals(generations), slot.crises], [3, true, []], "one roll and one generation per Seal, no crisis")
	# Stalled: households fed, but Very low taxes leave the treasury short.
	slot = kind.make_initial_state()
	rows = []
	var errors: Array[String] = []
	for i in 3:
		slot = _seal(kind, slot, STALLED if i == 0 else {})[0]
		rows.append([slot.politics.unrest_after, slot.town.stocks.coin, slot.memory.taxation.expectation, slot.objective.met, slot.objective.status])
		if i == 0:
			var locked: Variant = kind.open_plan(slot, errors)
			_check(not locked.apply_edits({"policy_taxation": "normal"}, errors), "the stalled taxes stay until September")
			_check(not errors.is_empty() and errors.back().contains("September 1252"), "the lock names September 1252")
	_eq(rows, [[79, 16, 23, 1, "active"], [73, 17, 22, 2, "active"], [67, 18, 21, 3, "active"]], "stalled route: three safe months, Coin 18 < 24")
	errors.clear()
	_check(kind.open_plan(slot, errors).apply_edits({"policy_taxation": "normal"}, errors), "in September the taxes may change again %s" % [errors])
	# An alternative plan also wins: no stance is hard-coded.
	slot = kind.make_initial_state()
	rows = []
	for i in 3:
		slot = _seal(kind, slot, ALTERNATIVE if i == 0 else {})[0]
		rows.append([slot.politics.unrest_after, slot.policy_record.grievance, slot.town.stocks.coin, slot.objective.status])
	_eq(rows, [[79, 10, 20, "active"], [73, 7, 25, "active"], [67, 5, 30, "complete"]], "High taxes, Full rations, six on food also complete")


func _test_forecast_draws_nothing() -> void:
	var kind := Kind.new("governance")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	var record: Dictionary = kind.project(slot, plan.freeze()).get_record()
	for edits in [PREPARED, STALLED, ALTERNATIVE, {"policy_immigration": "welcoming"}]:
		plan.apply_edits(edits, errors)
		var forecast: Variant = kind.project(slot, plan.freeze())
		Kind.project_policy_politics(slot, forecast, plan.get_policies())
		Kind.project_policy(slot, plan.get_policies())
		Policy.effects(forecast.get_record(), plan.get_policies(), slot.town.fixture_inputs, P8Kind.month_modifiers(slot))
	plan.reset_all()
	_eq(Rules.record_text(kind.project(slot, plan.freeze()).get_record()), Rules.record_text(record), "same plan, same forecast")
	_eq([slot.rng.get_draw_count(), slot.events.get_draw_count()], [0, 0], "forecasts draw neither a political roll nor an event")
	_eq([slot.policy, slot.memory, slot.eligible], [Slot.GOVERNANCE_POLICY, Slot.GOVERNANCE_MEMORY, Policy.open_eligibility(JUNE_1252)], "forecasts change no policy state")
	var projected := Kind.project_policy_politics(slot, kind.project(slot, plan.freeze()), plan.get_policies())
	_eq([projected.unrest_after, projected.risk_bp], [95, 775], "unchanged projection")


func _test_seal_sequence() -> void:
	var kind := Kind.new("normal")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	var plan: Variant = kind.open_plan(slot, errors)
	plan.apply_edits({"policy_taxation": "high", "policy_immigration": "closed"}, errors)
	var forecast: Variant = kind.project(slot, plan.freeze())
	var projected := Kind.project_policy_politics(slot, forecast, plan.get_policies())
	var policy := Kind.project_policy(slot, plan.get_policies())
	var step: Variant = kind.resolve(slot, plan.freeze())
	var next: Variant = step.get_state()
	_eq(Rules.record_text(step.get_outcome().record), Rules.record_text(forecast.get_record()), "the sealed month is the forecast month")
	var resolved: Dictionary = next.politics.duplicate()
	resolved.roll = 0
	resolved.overthrown = false
	_eq(_canon(resolved), _canon(projected), "the sealed politics are the projection plus one roll")
	_eq(_canon(next.policy_record), _canon(policy), "the sealed policy record is the projected one")
	_eq([next.politics.target, next.politics.unrest_after, next.politics.legitimacy_after, step.get_outcome().record.ledger.coin.background_applied],
		[10, 10, 61, 5], "High taxes in a calm March: target 10 holds Unrest at 10; +5 Coin")
	_eq([next.rng.get_draw_count(), next.rng.equals(RngScript.from_seed(42, 54)) == false], [1, true], "one political roll per Seal")
	var probe: Variant = slot.events.duplicate_rng()
	Crises.skip_generation(probe)
	_check(probe.equals(next.events), "one generation per Seal")
	_eq([slot.policy, slot.rng.get_draw_count(), slot.events.get_draw_count()], [Policy.DEFAULTS, 0, 0], "the committed baseline is unchanged")
	_eq(next.policy, {"immigration": "closed", "rationing": "full", "taxation": "high"}, "the sealed stances are committed")


func _test_replay() -> void:
	var result := Replay.run()
	_check(result.complete and result.agree, "repeated P9 replay complete and identical %s" % [result.errors])
	_eq(result.routes.prepared.status, "complete", "replay prepared route completes")
	_eq(result.routes.unchanged.status, "overthrown", "replay unchanged route is overthrown")
	_eq(result.routes.unchanged.counts.months, 2, "unchanged route ends at its second Seal")
	_eq([result.routes.stalled.status, result.routes.stalled.met, result.routes.stalled.coin], ["active", 3, 18], "replay stalled route stays active")
	_check(result.routes.normal.counts.months > 0, "Normal months replayed")
	_check(result.routes.normal.counts.policy_changes > 0 and result.routes.normal.counts.grievance_months > 0, "Normal replay exercises policy changes and grievance")
	print("P9 policy replay SHA-256 ", result.sha256)
