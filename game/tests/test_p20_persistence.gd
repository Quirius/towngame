extends SceneTree
## P20 persistence, headless: the version 20 slot codec over a real Hard
## chain (opening with both gates open, difficulty decision, Ambition
## decision, card commit, six Hard Seals) and a fresh-profile chain (opening
## with the gates closed, card, Seal) with exact round trips and outcomes, a
## cold store recovery, tampered files refused (a decision in the opening, a
## relabelled difficulty after Seals, a raised gate snapshot, a difficulty
## event that does not produce its slot, two kinds, an Ambition before the
## difficulty, extra keys), P19 and P20 files refusing each other
## (unsupported, never migrated), the memo store codec, the P20 records codec
## (difficulty, base and final score) and the P20 profile codec (the
## achievements folded from the awards in order, the 5 LP boundary, Hard and
## Ambitions never before their gate, the stored achievements checked).
## Writes only under user://p20_persistence_tests.
const S := preload("res://domain/p20_state.gd")
const M := preload("res://domain/p20_month.gd")
const D := preload("res://domain/p20_difficulty.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Codec := preload("res://persistence/p20_generation_codec.gd")
const P19Codec := preload("res://persistence/p19_generation_codec.gd")
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const StoreCodec := preload("res://app/p20_store_codec.gd")
const RecordsCodec := preload("res://persistence/p20_records_codec.gd")
const P19RecordsCodec := preload("res://persistence/p19_records_codec.gd")
const ProfileCodec := preload("res://persistence/p20_profile_codec.gd")
const P19ProfileCodec := preload("res://persistence/p19_profile_codec.gd")
const Envelope := preload("res://persistence/generation_envelope.gd")
const Store := preload("res://persistence/generation_store.gd")
const Recovery := preload("res://persistence/recovery_result.gd")
const ScoreRules := preload("res://domain/p12_score.gd")

const TEST_ROOT := "user://p20_persistence_tests"
const HARD_SEALS := 6

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	var chain := _hard_chain(1)
	var fresh := _fresh_chain(2)
	if chain.size() == 4 + HARD_SEALS and fresh.size() == 3:
		_test_round_trips(chain + fresh)
		_test_store(chain)
		_test_tampering(chain, fresh)
		_test_versions(chain)
		_test_memo(chain)
	else:
		_check(false, "the chains could not be built")
	_test_records()
	_test_profile()
	_remove_tree(TEST_ROOT)
	print("test_p20_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path + "/" + sub)
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + file)
	DirAccess.remove_absolute(path)


func _open(serial: int, gates: Dictionary) -> Variant:
	return S.open_p20(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), gates)


func _claim(slot: Variant) -> Variant:
	while not M.offer_view(slot).is_empty():
		var v := M.offer_view(slot)
		slot = M.choose(slot, v["token"], v["cards"][0]["id"]).get_state()
	return slot


## [[state, outcome] of the opening, the difficulty, the Ambition, a card
## commit, then HARD_SEALS Hard Seals (cards claimed before each)].
func _hard_chain(serial: int) -> Array:
	var s0: Variant = _open(serial, D.open_gates())
	var d: Variant = M.select_difficulty(s0, M.difficulty_event(M.difficulty_token(s0), "hard"))
	if not d.is_ok():
		return []
	var s1: Variant = d.get_state()
	var a: Variant = M.select_ambition(s1, M.choose_ambition_event(M.ambition_token(s1), "thriving", 1))
	if not a.is_ok():
		return []
	var s2: Variant = a.get_state()
	var view := M.offer_view(s2)
	var c: Variant = M.choose(s2, view["token"], view["cards"][0]["id"])
	if not c.is_ok():
		return []
	var s3: Variant = c.get_state()
	var out := [[s0, {}], [s1, d.get_outcome()], [s2, a.get_outcome()], [s3, c.get_outcome()]]
	var slot: Variant = _claim(s3)
	for i in HARD_SEALS:
		var r: Variant = M.resolve(slot, Guild.suggested_plan(slot).freeze())
		if not r.is_ok():
			return []
		out.append([r.get_state(), r.get_outcome()])
		slot = _claim(r.get_state())
	return out


## A fresh profile's run: [[opening (gates closed)], [card commit], [Seal]].
func _fresh_chain(serial: int) -> Array:
	var s0: Variant = _open(serial, D.closed_gates())
	var view := M.offer_view(s0)
	var c: Variant = M.choose(s0, view["token"], view["cards"][0]["id"])
	if not c.is_ok():
		return []
	var s1: Variant = c.get_state()
	var slot: Variant = _claim(s1)
	var r: Variant = M.resolve(slot, Guild.suggested_plan(slot).freeze())
	if not r.is_ok() or slot.generation != s1.generation:
		return []
	return [[s0, {}], [s1, c.get_outcome()], [r.get_state(), r.get_outcome()]]


func _encode(state: Variant, outcome: Dictionary) -> String:
	var errors: Array[String] = []
	var text := Codec.new("normal").encode(state, outcome, errors)
	_check(not text.is_empty() and errors.is_empty(), "encode generation %d: %s" % [state.generation, errors])
	return text


## text with the named change, checksum recomputed (so only the content
## checks can refuse it).
func _reseal(text: String, case: String) -> String:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return ""
	var d: Dictionary = data
	match case:
		"decided opening":
			d["state"]["difficulty"]["level"] = "hard"
		"raised gates":
			d["state"]["difficulty"]["unlocked"]["hard"] = true
			d["state"]["difficulty"]["unlocked"]["ambitions"] = true
		"relabelled":
			d["state"]["difficulty"]["level"] = "normal"
		"other level":
			d["difficulty_event"]["level"] = "normal"
		"two kinds":
			d["choices"] = {}
		"difficulty key":
			d["state"]["difficulty"]["factor"] = "2"
		"envelope key":
			d["difficulty"] = null
		"run kind":
			d["run_kind"] = "p19_ambitions"
		"version":
			d["envelope_version"] = "19"
		"ambition first":
			d["state"]["difficulty"]["level"] = "pending"
			d["before"]["difficulty"]["level"] = "pending"
		"record score":
			d["records"][0]["score"] = str(int(d["records"][0]["score"]) + 1)
		"record hard":
			d["records"][0]["difficulty"] = "hard"
		"achievements":
			d["achievements"]["hard"] = true
		_:
			return ""
	return Envelope.seal_payload(d)


func _test_round_trips(chain: Array) -> void:
	var codec := Codec.new("normal")
	for i in chain.size():
		var state: Variant = chain[i][0]
		var outcome: Dictionary = chain[i][1]
		var text := _encode(state, outcome)
		var back: Variant = codec.decode(text)
		_check(back.is_valid(), "decode generation %d: %s" % [state.generation, back.errors])
		if not back.is_valid():
			continue
		_eq(back.get_state().to_text(), state.to_text(), "exact slot of generation %d" % state.generation)
		var want: Dictionary = outcome.duplicate(true)
		_eq(back.get_outcome(), want, "exact outcome of generation %d" % state.generation)
		_eq(_encode(back.get_state(), back.get_outcome()), text, "byte-identical re-encode of generation %d" % state.generation)
	var last: Variant = chain[3 + HARD_SEALS][0]
	_eq([last.difficulty_level(), last.sealed_months()], ["hard", HARD_SEALS], "the Hard chain")
	_check(int(chain[3 + HARD_SEALS][1]["difficulty"]["effective"]) > int(chain[3 + HARD_SEALS][1]["difficulty"]["pressure"]),
		"the last Hard Seal ran above the Normal pressure")


func _test_store(chain: Array) -> void:
	var dir := TEST_ROOT + "/store"
	DirAccess.make_dir_recursive_absolute(dir)
	var store := Store.new(dir, null, Codec.new("normal"))
	for entry in chain:
		var write: Variant = store.write_generation(entry[0], entry[1])
		_check(write.status == preload("res://persistence/write_result.gd").Status.COMMITTED, "write generation %d" % entry[0].generation)
	var cold := Store.new(dir, null, Codec.new("normal"))
	var recovery: Variant = cold.recover()
	_check(recovery.status == Recovery.Status.LOADED, "a cold store loads the latest generation")
	if recovery.status == Recovery.Status.LOADED:
		var last: Variant = chain.back()[0]
		_eq(recovery.envelope.get_state().to_text(), last.to_text(), "the latest Hard Seal")
		_eq(recovery.envelope.get_outcome()["difficulty"]["level"], "hard", "its outcome replays the Hard Seal")


func _test_tampering(chain: Array, fresh: Array) -> void:
	var codec := Codec.new("normal")
	var opening := _encode(fresh[0][0], {})
	_check(not codec.decode(_reseal(opening, "decided opening")).is_valid(), "Hard in an opening founded with Hard locked")
	_check(not codec.decode(_reseal(opening, "raised gates")).is_valid(), "a raised gate snapshot does not match the fixed opening (pending) and fails")
	var open_all := _encode(chain[0][0], {})
	_check(not codec.decode(_reseal(open_all, "decided opening")).is_valid(), "a decision inside an opening")
	_check(not codec.decode(_reseal(open_all, "difficulty key")).is_valid(), "an extra difficulty key")
	_check(not codec.decode(_reseal(open_all, "envelope key")).is_valid(), "an extra envelope key")
	var decision := _encode(chain[1][0], chain[1][1])
	_check(not codec.decode(_reseal(decision, "other level")).is_valid(), "a difficulty event that does not produce its slot")
	_check(not codec.decode(_reseal(decision, "two kinds")).is_valid(), "a generation of two kinds")
	var ambition := _encode(chain[2][0], chain[2][1])
	_check(not codec.decode(_reseal(ambition, "ambition first")).is_valid(), "an Ambition before the difficulty")
	var seal := _encode(chain.back()[0], chain.back()[1])
	_check(not codec.decode(_reseal(seal, "relabelled")).is_valid(), "a Hard Seal relabelled Normal")
	_check(codec.decode(seal).is_valid(), "the genuine Seal still decodes")
	var fresh_seal := _encode(fresh[2][0], fresh[2][1])
	_check(not codec.decode(_reseal(fresh_seal, "raised gates")).is_valid(), "a fresh run cannot claim open gates after the fact")


func _test_versions(chain: Array) -> void:
	var p20 := _encode(chain[0][0], {})
	var p19_envelope: Variant = P19Codec.new("normal").decode(p20)
	_check(not p19_envelope.is_valid() and p19_envelope.is_unsupported(), "a P20 file is unsupported for the P19 codec")
	var s0: Variant = P19Slot.open_p19(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())
	var errors: Array[String] = []
	var p19 := P19Codec.new("normal").encode(s0, {}, errors)
	var back: Variant = Codec.new("normal").decode(p19)
	_check(not back.is_valid() and back.is_unsupported(), "a P19 file is unsupported for the P20 codec")
	_check(not Codec.new("normal").decode(_reseal(p20, "run kind")).is_valid(), "a foreign run kind")
	_check(not Codec.new("normal").decode(_reseal(p20, "version")).is_valid(), "a foreign version")
	errors.clear()
	_eq(Codec.new("normal").encode(s0, {}, errors), "", "a P19 slot is never encoded as P20")


func _test_memo(chain: Array) -> void:
	var dir := TEST_ROOT + "/memo"
	DirAccess.make_dir_recursive_absolute(dir)
	var memo := StoreCodec.new("normal")
	var store := Store.new(dir, null, memo)
	for entry in chain:
		store.write_generation(entry[0], entry[1])
	_check(memo.memo_hits >= chain.size(), "the write's digest read is answered from the memo")
	var hits := memo.memo_hits
	var recovery: Variant = Store.new(dir, null, memo).recover()
	_check(recovery.status == Recovery.Status.LOADED and memo.memo_hits == hits, "a recovery decodes in full")


# --- Records -------------------------------------------------------------------------------------

func _record(serial: int, base: int, level: String, ambition: String = "none", tier: int = 0) -> Dictionary:
	return {"ambition": ambition, "ambition_complete": ambition != "none", "ambition_month": 3 if ambition != "none" else 0, "ambition_tier": tier,
		"base_score": base, "best_index": 15002, "best_points": mini(base, 50), "completed": 0, "crises": 0, "difficulty": level, "end_index": 15011,
		"final_generation": 21, "final_population": 50, "id": "normal_run_%06d" % serial, "months": 10, "peak_development": 0, "peak_population": 60,
		"policy_changes": 0, "reason": "overthrown", "rules": ScoreRules.RULES_ID, "score": D.final_score(level, base), "serial": serial,
		"shortage_months": 0, "slot": "normal", "start_index": 15002, "started_generation": 0, "survived": 9}


func _test_records() -> void:
	_eq(RecordsCodec.p20_record_errors(_record(1, 420, "normal")), [], "a Normal record")
	_eq(RecordsCodec.p20_record_errors(_record(1, 420, "hard")), [], "a Hard record (630)")
	_eq(_record(1, 420, "hard")["score"], 630, "floor(420 x 1.5)")
	_eq(RecordsCodec.p20_record_errors(_record(1, ScoreRules.max_total(), "hard")), [], "the Hard maximum")
	var wrong := _record(1, 420, "hard")
	wrong["score"] = 631
	_check(not RecordsCodec.p20_record_errors(wrong).is_empty(), "a score that is not the base score at its difficulty")
	var normal_scaled := _record(1, 420, "normal")
	normal_scaled["score"] = 630
	_check(not RecordsCodec.p20_record_errors(normal_scaled).is_empty(), "no factor on Normal")
	var unknown := _record(1, 420, "nightmare")
	unknown["score"] = 420
	_check(not RecordsCodec.p20_record_errors(unknown).is_empty(), "an unknown difficulty")
	var too_high := _record(1, ScoreRules.max_total() + 1, "hard")
	_check(not RecordsCodec.p20_record_errors(too_high).is_empty(), "the base score keeps the P12 bound")
	var book := RecordsCodec.new_book()
	book.records = [_record(1, 499, "normal"), _record(2, 600, "hard", "thriving", 1)]
	book.generation = 2
	var errors: Array[String] = []
	var text := RecordsCodec.new().encode(book, {}, errors)
	_check(not text.is_empty(), "a records book encodes: %s" % [errors])
	var back: Variant = RecordsCodec.new().decode(text)
	_check(back.is_valid() and (back.get_state().records as Array).size() == 2, "and decodes")
	_check(not RecordsCodec.new().decode(_reseal(text, "record score")).is_valid(), "a tampered final score is refused")
	_check(not RecordsCodec.new().decode(_reseal(text, "record hard")).is_valid(), "a Normal record relabelled Hard is refused")
	var p19: Variant = P19RecordsCodec.new().decode(text)
	_check(not p19.is_valid() and p19.is_unsupported(), "P20 records are unsupported for P19")


# --- Profile ---------------------------------------------------------------------------------------

func _ledger(records: Array) -> Array:
	var entries := []
	var balance := 0
	for r in records:
		var e := ProfileCodec.p20_award_entry(r, balance)
		balance = e["balance"]
		entries.append(e)
	return entries


func _test_profile() -> void:
	var fold := ProfileCodec.p20_fold(_ledger([_record(1, 499, "normal")]), "normal")
	_eq([fold.errors, fold.achievements["ambitions"]], [[], false], "4 LP from the score opens nothing")
	fold = ProfileCodec.p20_fold(_ledger([_record(1, 500, "normal")]), "normal")
	_eq([fold.errors, fold.achievements["ambitions"], fold.achievements["ambitions_by"], fold.achievements["hard"]], [[], true, 1, false],
		"5 LP from the score opens the Ambitions")
	var genuine := [_record(1, 380, "normal"), _record(2, 520, "normal"), _record(3, 260, "normal", "thriving", 1), _record(4, 400, "hard"),
		_record(5, 300, "hard", "thriving", 2)]
	fold = ProfileCodec.p20_fold(_ledger(genuine), "normal")
	_eq(fold.errors, [], "a genuine ladder folds")
	_eq([fold.achievements["ambitions_by"], fold.achievements["hard_by"], fold.unlocked["thriving"]], [2, 3, 3], "Ambitions by run 2, Hard by run 3")
	_eq(fold.balance, 3 + 5 + (2 + 1) + 6 + (4 + 2), "LP: floor(final / 100) + the fixed reward (never multiplied)")
	fold = ProfileCodec.p20_fold(_ledger([_record(1, 900, "hard")]), "normal")
	_check(not (fold.errors as Array).is_empty(), "a Hard award before Hard was opened is refused")
	fold = ProfileCodec.p20_fold(_ledger([_record(1, 900, "normal", "trade", 1)]), "normal")
	_check(not (fold.errors as Array).is_empty(), "an Ambition award before the Ambitions were opened is refused")
	fold = ProfileCodec.p20_fold(_ledger([_record(1, 600, "normal"), _record(2, 300, "normal", "trade", 2)]), "normal")
	_check(not (fold.errors as Array).is_empty(), "a tier above I needs the tier below")
	var forged := _ledger([_record(1, 500, "normal")])
	forged[0]["score"] = 750
	forged[0]["lp"] = 7
	forged[0]["balance"] = 7
	fold = ProfileCodec.p20_fold(forged, "normal")
	_check(not (fold.errors as Array).is_empty(), "a Normal award with a scaled score is refused")
	var dup := _ledger([_record(1, 500, "normal")])
	dup.append(ProfileCodec.p20_award_entry(_record(1, 500, "normal"), int(dup[0]["balance"])))
	_check(not (ProfileCodec.p20_fold(dup, "normal").errors as Array).is_empty(), "a duplicate award is refused")
	var purchase := ProfileCodec.p20_purchase_entry(1, "food", 1, 5)
	_eq([purchase["difficulty"], purchase["base_score"]], ["none", 0], "purchases carry no difficulty")
	var ledger := _ledger([_record(1, 500, "normal")])
	ledger.append(purchase)
	_eq(ProfileCodec.p20_fold(ledger, "normal").errors, [], "a purchase on top of an award")
	var odd := purchase.duplicate()
	odd["difficulty"] = "hard"
	var odd_ledger := _ledger([_record(1, 500, "normal")])
	odd_ledger.append(odd)
	_check(not (ProfileCodec.p20_fold(odd_ledger, "normal").errors as Array).is_empty(), "a purchase with a difficulty is refused")
	var book := ProfileCodec.p20_new_book("normal")
	book.entries = _ledger(genuine)
	book.generation = book.entries.size()
	var errors: Array[String] = []
	var text := ProfileCodec.new("normal").encode(book, {}, errors)
	_check(not text.is_empty(), "the profile encodes: %s" % [errors])
	var back: Variant = ProfileCodec.new("normal").decode(text)
	_check(back.is_valid(), "and decodes")
	var bad := _ledger([_record(1, 500, "normal")])
	var small := ProfileCodec.p20_new_book("normal")
	small.entries = bad
	small.generation = 1
	var small_text := ProfileCodec.new("normal").encode(small, {}, errors)
	_check(not ProfileCodec.new("normal").decode(_reseal(small_text, "achievements")).is_valid(), "stored achievements must equal the fold")
	var p19: Variant = P19ProfileCodec.new("normal").decode(text)
	_check(not p19.is_valid() and p19.is_unsupported(), "a P20 profile is unsupported for P19")
