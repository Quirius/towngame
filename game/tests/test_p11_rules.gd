extends SceneTree
## P11 Legacy rules, in memory (no storage, no UI): the exact talent bonus
## and its carry, the Legacy modifier keys, P10 parity without talents,
## forecasts that change nothing, Preparedness, awards, prices, the ledger
## fold and its tamper checks, the Legacy challenge's prepared start and the
## P11 replay.

const Rules := preload("res://domain/p4_rules.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const LegacySlot := preload("res://domain/p11_state.gd")
const Kind := preload("res://app/p11_run_kind.gd")
const ChronicleKind := preload("res://app/p10_run_kind.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const ProfileCodec := preload("res://persistence/p11_profile_codec.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const RecordsCodec := preload("res://persistence/p10_records_codec.gd")
const Challenge := preload("res://app/p11_legacy_challenge.gd")
const Replay := preload("res://app/p11_replay_diagnostic.gd")
const ChronicleReplay := preload("res://app/p10_replay_diagnostic.gd")
const P9State := preload("res://domain/p9_state.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_bonus_math()
	_test_modifier_keys()
	_test_awards_and_prices()
	_test_p10_parity()
	_test_forecast_and_seal()
	_test_preparedness()
	_test_ledger_fold()
	_test_block_rules()
	_test_challenge_start()
	_test_replay()
	print("test_p11_rules: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(typeof(actual) == typeof(expected) and actual == expected, "%s (expected %s, got %s)" % [label, expected, actual])


func _canon(value: Variant) -> String:
	return JSON.stringify(value, "", true)


func _test_bonus_math() -> void:
	_eq(Array(Rules.legacy_bonus(0, 500, 0)), [0, 0], "zero output mints nothing")
	_eq(Array(Rules.legacy_bonus(0, 500, 9999)), [0, 9999], "zero output keeps the carry")
	_eq(Array(Rules.legacy_bonus(10, 100, 0)), [0, 1000], "1% of 10 is a carried tenth")
	_eq(Array(Rules.legacy_bonus(10, 100, 9000)), [1, 0], "the carry completes a unit")
	_eq(Array(Rules.legacy_bonus(37, 300, 9999)), [2, 1099], "37 x 3% + 0.9999 = 2.1099")
	_eq(Array(Rules.legacy_bonus(100, 500, 0)), [5, 0], "5% of 100")
	_eq(Array(Rules.legacy_bonus(7, 0, 4321)), [0, 4321], "no rank: the carry stays")
	for bad in [[-1, 100, 0], [1, -1, 0], [1, 100, -1], [1, 100, 10000], [1, Rules.LEGACY_BONUS_BP_MAX + 1, 0], [Rules.STOCK_MAX + 1, 10000, 0]]:
		_check(Rules.legacy_bonus(bad[0], bad[1], bad[2]).is_empty(), "out of range refused %s" % [bad])
	# Exhaustive small grid: units are conserved exactly.
	for base in range(0, 41):
		for rank in range(0, Legacy.MAX_RANK + 1):
			for carry in [0, 1, 4999, 9999]:
				var step := Rules.legacy_bonus(base, Legacy.bonus_bp(rank), carry)
				var units: int = base * Legacy.bonus_bp(rank) + carry if base > 0 else carry
				_check(step.size() == 2 and step[0] * Legacy.UNIT + step[1] == units and step[1] >= 0 and step[1] < Legacy.UNIT,
					"exact units base %d rank %d carry %d" % [base, rank, carry])


func _neutral() -> Dictionary:
	return {"absent_pct": 0, "coin_flow_delta": 0, "food_crisis_pct": 100, "food_output_pct": 100, "heating_need_pct": 100,
		"immigration_pct": 100, "ration_pct": 100, "topup_pct": 100, "wood_output_pct": 100}


func _test_modifier_keys() -> void:
	var legacy := _neutral()
	legacy.merge(Legacy.modifiers({"food": 2, "preparedness": 1, "stone": 0, "wood": 5}, {"food": 10, "stone": 0, "wood": 9999}))
	_check(Rules.validate_modifiers(legacy).is_empty(), "the Legacy key set is accepted")
	_eq(legacy.size(), Rules.LEGACY_MODIFIER_KEYS.size(), "exactly the Legacy keys")
	for key in ["food_bonus_bp", "food_carry", "stone_carry"]:
		for value in [-1, 10000 if key.ends_with("carry") else Rules.LEGACY_BONUS_BP_MAX + 1, "5"]:
			var bad := legacy.duplicate()
			bad[key] = value
			_check(not Rules.validate_modifiers(bad).is_empty(), "%s = %s refused" % [key, value])
	var missing := legacy.duplicate()
	missing.erase("wood_carry")
	_check(not Rules.validate_modifiers(missing).is_empty(), "an incomplete Legacy set is refused")
	_check(Rules.validate_modifiers(_neutral()).is_empty(), "the P9 policy set is still accepted unchanged")


func _test_awards_and_prices() -> void:
	for pair in [[0, 0], [1, 0], [99, 0], [100, 1], [199, 1], [4066, 40], [15500, 155], [-5, 0]]:
		_eq(Legacy.award_lp(pair[0]), pair[1], "award of %d" % pair[0])
	_eq([Legacy.cost_of(1), Legacy.cost_of(2), Legacy.cost_of(3), Legacy.cost_of(4), Legacy.cost_of(5)], [5, 10, 20, 40, 80], "rank prices")
	_eq([Legacy.cost_of(0), Legacy.cost_of(6)], [-1, -1], "no price outside ranks 1..5")
	_eq(Legacy.TALENTS, ["food", "wood", "stone", "preparedness"], "four talents")
	_eq([Legacy.bonus_bp(1), Legacy.bonus_bp(5), Legacy.start_food({"preparedness": 3})], [100, 500, 15], "1% per rank, 5 Food per rank")


func _make(profile: String, ranks: Dictionary) -> Kind:
	return Replay.make_kind(profile, ranks)


## P11 without talents is P10 exactly: the same records, rows and totals.
func _test_p10_parity() -> void:
	var p10 := ChronicleReplay.make_kind("normal")
	var p11 := _make("normal", Legacy.empty_ranks())
	var a: Variant = p10.make_initial_state()
	var b: Variant = p11.make_initial_state()
	_eq(_canon(b.town.to_dict()), _canon(a.town.to_dict()), "the same opening town")
	var errors: Array[String] = []
	for i in 24:
		var pa: Variant = p10.open_plan(a, errors)
		var pb: Variant = p11.open_plan(b, errors)
		if i == 0:
			pa.apply_edits(ChronicleReplay.STEADY, errors)
			pb.apply_edits(ChronicleReplay.STEADY, errors)
		var sa: Variant = p10.resolve(a, pa.freeze())
		var sb: Variant = p11.resolve(b, pb.freeze())
		_check(sa.is_ok() and sb.is_ok(), "both months resolve %d" % i)
		if not sa.is_ok() or not sb.is_ok():
			return
		_eq(Rules.record_text(sb.get_outcome().record), Rules.record_text(sa.get_outcome().record), "month %d record equals P10" % (i + 1))
		a = sa.get_state()
		b = sb.get_state()
		_eq(Chronicle.canonical(b.chronicle.back(), Chronicle.row_schema()), Chronicle.canonical(a.chronicle.back(), Chronicle.row_schema()), "month %d row equals P10" % (i + 1))
		_check(Legacy.is_zero_carry(b.carry), "no carry without talents")
		if a.is_finished():
			break
	_eq([b.total, b.status], [a.total, a.status], "same total and status")


func _test_forecast_and_seal() -> void:
	var ranks := {"food": 3, "preparedness": 0, "stone": 2, "wood": 1}
	var kind := _make("normal", ranks)
	var slot: LegacySlot = kind.make_initial_state()
	var errors: Array[String] = []
	var units := {"food": 0, "stone": 0, "wood": 0}
	var bonuses := {"food": 0, "stone": 0, "wood": 0}
	var saw_carry := false
	for i in 18:
		var plan: Variant = kind.open_plan(slot, errors)
		if i == 0:
			plan.apply_edits(ChronicleReplay.STEADY, errors)
		var frozen: Variant = plan.freeze()
		var carry := _canon(slot.carry)
		var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
		var forecast: Variant = kind.project(slot, frozen)
		var again: Variant = kind.project(slot, frozen)
		_check(forecast.is_ok() and Rules.record_text(forecast.get_record()) == Rules.record_text(again.get_record()), "the forecast is repeatable")
		_eq(_canon(slot.carry), carry, "a forecast never commits the carry")
		_eq([slot.rng.get_draw_count(), slot.events.get_draw_count()], draws, "a forecast draws nothing")
		var bonus := Legacy.month_bonus(forecast.get_record(), slot.talents, slot.carry)
		var step: Variant = kind.resolve(slot, frozen)
		_check(step.is_ok(), "month %d seals" % (i + 1))
		if not step.is_ok():
			return
		var record: Dictionary = step.get_outcome().record
		_eq(Rules.record_text(record), Rules.record_text(forecast.get_record()), "month %d forecast equals its Seal" % (i + 1))
		var next: LegacySlot = step.get_state()
		for r in Legacy.PRODUCTION_TALENTS:
			var month: Dictionary = bonus[r]
			_eq(next.carry[r], month.carry_after, "month %d %s carry committed once" % [i + 1, r])
			_eq(next.carry_before[r], slot.carry[r], "month %d %s carry before kept" % [i + 1, r])
			_eq(record.ledger[r].production, month.base + month.bonus, "month %d %s production = job output + bonus" % [i + 1, r])
			_eq(record.workforce.output[r], month.base, "month %d %s job output unscaled by talents" % [i + 1, r])
			_eq(record.ledger[r].background_flow, slot.town.fixture_inputs.background_flow[r], "month %d %s background flow unscaled" % [i + 1, r])
			units[r] += month.base * Legacy.bonus_bp(ranks[r])
			bonuses[r] += month.bonus
			saw_carry = saw_carry or next.carry[r] > 0
		_eq(_canon(next.talents), _canon(ranks), "the run keeps its talent snapshot")
		slot = next
		if slot.is_finished():
			break
	for r in Legacy.PRODUCTION_TALENTS:
		_eq(units[r], Legacy.UNIT * bonuses[r] + int(slot.carry[r]), "%s: nothing rounded away over the run" % r)
	_check(saw_carry, "fractions were carried")
	_check(bonuses.food > 0, "food talent produced a bonus")


func _test_preparedness() -> void:
	var plain: LegacySlot = _make("normal", Legacy.empty_ranks()).make_initial_state()
	var normal := P9State.establish("normal")
	_eq(plain.town.stocks["food"], normal.town.stocks["food"], "no rank: the P9 Normal opening Food")
	for rank in range(1, Legacy.MAX_RANK + 1):
		var ranks := Legacy.empty_ranks()
		ranks.preparedness = rank
		var slot: LegacySlot = _make("normal", ranks).make_initial_state()
		_eq(slot.town.stocks["food"], normal.town.stocks["food"] + 5 * rank, "Preparedness %d adds %d Food" % [rank, 5 * rank])
		_eq(slot.opening_facts().stocks.food, slot.town.stocks["food"], "the opening facts include it")
	var ranks := {"food": 0, "preparedness": 2, "stone": 0, "wood": 0}
	var kind := _make("normal", ranks)
	var slot: LegacySlot = kind.make_initial_state()
	var errors: Array[String] = []
	var step: Variant = kind.resolve(slot, kind.open_plan(slot, errors).freeze())
	_check(step.is_ok(), "a Preparedness run seals")
	var record: Dictionary = step.get_outcome().record
	_eq(record.opening.stocks.food, normal.town.stocks["food"] + 10, "the first month opens with the extra Food")
	_eq(step.get_state().town.stocks["food"], record.ledger.food.closing, "and the next month is the month's closing, never a second bonus")


func _ledger(entries: Array, profile: String = "normal") -> Dictionary:
	return ProfileCodec.fold(entries, profile)


func _test_ledger_fold() -> void:
	var record := {"id": "normal_run_000001", "score": 4066, "serial": 1}
	var award := ProfileCodec.award_entry(record, 0)
	_eq([award.lp, award.balance], [40, 40], "award entry")
	var entries := [award]
	var balance := 40
	var ranks := Legacy.empty_ranks()
	for talent in ["preparedness", "food", "food", "food"]:
		var entry := ProfileCodec.purchase_entry(entries.size(), talent, ranks[talent] + 1, balance)
		entries.append(entry)
		ranks[talent] += 1
		balance = entry.balance
	var folded := _ledger(entries)
	_check((folded.errors as Array).is_empty(), "a valid ledger folds: %s" % [folded.errors])
	_eq([folded.balance, folded.earned, folded.spent, folded.ranks.food, folded.ranks.preparedness], [0, 40, 40, 3, 1], "balance and ranks")
	# Tampering is refused.
	for name in ["wrong price", "skipped rank", "wrong balance", "inflated award", "unknown talent", "wrong purchase id", "wrong award id",
			"reset in the real profile", "overspend", "duplicate award", "unknown kind"]:
		var copy := entries.duplicate(true)
		_tamper(copy, name, record)
		_check(not (_ledger(copy).errors as Array).is_empty(), "ledger refuses " + name)
	# Highest rank and zero awards.
	var rich := [ProfileCodec.award_entry({"id": "normal_run_000001", "score": 99, "serial": 1}, 0),
		ProfileCodec.award_entry({"id": "normal_run_000002", "score": 15500, "serial": 2}, 0)]
	_eq([rich[0].lp, rich[0].balance], [0, 0], "a zero award is recorded")
	var b := 155
	for rank in range(1, Legacy.MAX_RANK + 1):
		var entry := ProfileCodec.purchase_entry(rich.size(), "stone", rank, b)
		rich.append(entry)
		b = entry.balance
	_check((_ledger(rich).errors as Array).is_empty(), "five stone ranks cost exactly 155")
	rich.append(ProfileCodec.purchase_entry(rich.size(), "stone", 6, 0))
	_check(not (_ledger(rich).errors as Array).is_empty(), "no sixth rank")
	# The practice profile may reset; awards keep their order across resets.
	var practice := [award, ProfileCodec.reset_entry(1)]
	var reset := _ledger(practice, "challenge")
	_check((reset.errors as Array).is_empty() and reset.balance == 0, "practice reset to 0 LP")
	practice.append(ProfileCodec.award_entry({"id": "normal_run_000002", "score": 500, "serial": 2}, 0))
	_check((_ledger(practice, "challenge").errors as Array).is_empty(), "a later practice award after a reset")


func _tamper(e: Array, name: String, record: Dictionary) -> void:
	match name:
		"wrong price":
			e[1].cost = 4
			e[1].balance = 36
		"skipped rank":
			e[2].rank = 2
		"wrong balance":
			e[0].balance = 41
		"inflated award":
			e[0].lp = 41
			e[0].balance = 41
		"unknown talent":
			e[1].talent = "gold"
		"wrong purchase id":
			e[1].id = "purchase_000009"
		"wrong award id":
			e[0].id = "normal_run_000002"
		"reset in the real profile":
			e.append(ProfileCodec.reset_entry(e.size()))
		"overspend":
			e.append(ProfileCodec.purchase_entry(e.size(), "food", 4, 0))
		"duplicate award":
			e.append(ProfileCodec.award_entry(record, 0))
		"unknown kind":
			e[0].kind = "gift"


func _test_block_rules() -> void:
	var zero := Legacy.zero_carry()
	var ranks := {"food": 1, "preparedness": 0, "stone": 0, "wood": 0}
	var block := {"carry": zero, "carry_before": zero, "prepared": 0, "talents": ranks}
	_check(Legacy.block_errors(block, "normal", 0).is_empty(), "an opening block")
	var carried := block.duplicate(true)
	carried.carry.food = 10
	_check(not Legacy.block_errors(carried, "normal", 0).is_empty(), "no carry at an opening")
	_check(Legacy.block_errors(carried, "normal", 3).is_empty(), "a later month carries")
	var wrong := carried.duplicate(true)
	wrong.carry.stone = 5
	_check(not Legacy.block_errors(wrong, "normal", 3).is_empty(), "no carry without a rank")
	var prepared := {"carry": zero, "carry_before": zero, "prepared": 58, "talents": Legacy.empty_ranks()}
	_check(Legacy.block_errors(prepared, "challenge", 58).is_empty(), "a prepared start in the challenge")
	_check(not Legacy.block_errors(prepared, "normal", 58).is_empty(), "never in Normal")
	_check(not Legacy.block_errors(prepared, "challenge", 57).is_empty(), "never before its prepared months")
	var talented := prepared.duplicate(true)
	talented.talents.food = 1
	_check(not Legacy.block_errors(talented, "challenge", 58).is_empty(), "a prepared start has no talents")
	var high := block.duplicate(true)
	high.talents.wood = 6
	_check(not Legacy.block_errors(high, "normal", 0).is_empty(), "no rank above 5")


func _test_challenge_start() -> void:
	var kind := _make("challenge", Legacy.empty_ranks())
	var prepared := Challenge.prepare(kind, 0, 1)
	_check(prepared.has("state"), "the Legacy challenge is prepared: %s" % [prepared.get("errors", [])])
	if not prepared.has("state"):
		return
	var slot: LegacySlot = prepared.state
	_check(slot.prepared > 0 and slot.is_prepared_turn() and not slot.is_finished(), "a near-defeat start that is not yet ended")
	_eq(slot.sealed_months(), slot.prepared, "prepared = the months already sealed")
	_check(slot.total > 0 and (slot.chronicle as Array).size() == slot.prepared, "with legitimate scored history")
	_eq(slot.generation, slot.prepared, "one generation per sealed month")
	_check(Chronicle.validate(slot.chronicle, slot.folded, slot.opening_facts()).is_empty(), "the history validates")
	var errors: Array[String] = []
	var step: Variant = kind.resolve(slot, kind.open_plan(slot, errors).freeze())
	_check(step.is_ok(), "the prepared Seal resolves")
	var ended: LegacySlot = step.get_state()
	_eq(ended.status, "overthrown", "the prepared Seal is a guaranteed defeat")
	_eq(ended.chronicle.back().points, 0, "the defeat month scores 0")
	_eq(ended.total, slot.total, "every earlier point is kept")
	var again: Variant = kind.resolve(slot, kind.open_plan(slot, errors).freeze())
	_eq(again.get_state().status, "overthrown", "the same defeat every time")
	var record := RecordBook.record_of(ended)
	_check(not record.is_empty() and RecordsCodec.record_errors(record).is_empty(), "a valid final record")
	_check(Legacy.award_lp(record.score) >= Legacy.cost_of(1), "the award buys at least one rank")
	var second := Challenge.prepare(kind, 70, 2)
	_check(second.has("state") and second.state.started == 70 and second.state.serial == 2 and second.state.prepared == slot.prepared,
		"a restart prepares the same start in a later generation")


func _test_replay() -> void:
	var result := Replay.run()
	_check(result.complete and result.agree, "P11 legacy replay completes and agrees: %s" % [result.errors])
	_check(Replay.format_status(result).contains("MATCH (") and not Replay.format_status(result).contains("FAIL"), Replay.format_status(result))
	print("P11 legacy replay SHA-256 %s" % result.sha256)
	var challenge: Dictionary = result.routes.get("challenge", {})
	_eq(challenge.get("status", ""), "overthrown", "replay: challenge ends in defeat")
	_eq(challenge.get("balance", -1), int(challenge.get("lp", 0)) - 5, "replay: Preparedness costs exactly 5 LP")
	_eq(challenge.get("next_food", -1), P9State.establish("normal").town.stocks["food"] + 5, "replay: the next settlement starts with 5 more Food")
