extends SceneTree
## P19 persistence, headless: the version 19 slot codec over a real chain
## (opening, Ambition decision, card commit, Seal) with exact round trips and
## outcomes, a cold store recovery, tampered files refused (a decision in the
## opening, a decision event that does not produce its slot, a changed family
## after a Seal, a forged carry, a card commit before the decision, a forged
## tier, extra keys), P18 and P19 files refusing each other (unsupported,
## never migrated), the memo store codec, the P19 records codec (Ambition
## fields and their consistency) and the P19 profile codec (award LP, the
## unlock ladder folded from awards only, a tier never earned without the one
## below, Ambitions only on awards, the stored unlocked tiers checked).
## Writes only under user://p19_persistence_tests.
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const P18Slot := preload("res://domain/p18_state.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Codec := preload("res://persistence/p19_generation_codec.gd")
const P18Codec := preload("res://persistence/p18_generation_codec.gd")
const StoreCodec := preload("res://app/p19_store_codec.gd")
const RecordsCodec := preload("res://persistence/p19_records_codec.gd")
const P18RecordsCodec := preload("res://persistence/p18_records_codec.gd")
const ProfileCodec := preload("res://persistence/p19_profile_codec.gd")
const P18ProfileCodec := preload("res://persistence/p18_profile_codec.gd")
const Envelope := preload("res://persistence/generation_envelope.gd")
const Store := preload("res://persistence/generation_store.gd")
const Recovery := preload("res://persistence/recovery_result.gd")
const ScoreRules := preload("res://domain/p12_score.gd")

const TEST_ROOT := "user://p19_persistence_tests"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	var chain := _chain(1)
	if chain.size() == 4:
		_test_round_trips(chain)
		_test_store(chain)
		_test_tampering(chain)
		_test_versions(chain)
		_test_memo(chain)
	else:
		_check(false, "the chain could not be built")
	_test_records()
	_test_profile()
	_remove_tree(TEST_ROOT)
	print("test_p19_persistence: %d checks, %d failures" % [_checks, _failures])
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


func _open(serial: int) -> Variant:
	return P19Slot.open_p19(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one())


## [[state, outcome] of the opening, the decision, a card commit, a Seal].
func _chain(serial: int) -> Array:
	var s0: Variant = _open(serial)
	var d: Variant = P19M.select(s0, P19M.choose_ambition_event(P19M.ambition_token(s0), "thriving", 1))
	if not d.is_ok():
		return []
	var s1: Variant = d.get_state()
	var view := P19M.offer_view(s1)
	var c: Variant = P19M.choose(s1, view["token"], view["cards"][0]["id"])
	if not c.is_ok():
		return []
	var s2: Variant = c.get_state()
	while not P19M.offer_view(s2).is_empty():
		var v := P19M.offer_view(s2)
		s2 = P19M.choose(s2, v["token"], v["cards"][0]["id"]).get_state()
	var r: Variant = P19M.resolve(s2, Guild.suggested_plan(s2).freeze())
	if not r.is_ok():
		return []
	return [[s0, {}], [s1, d.get_outcome()], [s2, c.get_outcome()] if s2.generation == s1.generation + 1 else [s2, {}], [r.get_state(), r.get_outcome()]]


func _encode(state: Variant, outcome: Dictionary) -> String:
	var errors: Array[String] = []
	var text := Codec.new("normal").encode(state, outcome, errors)
	_check(not text.is_empty() and errors.is_empty(), "encode generation %d: %s" % [state.generation, errors])
	return text


## text with the named change, checksum recomputed (so only the content
## checks can refuse it).
func _reseal(text: String, case: String, extra: Variant = null) -> String:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return ""
	var d: Dictionary = data
	match case:
		"decision in opening":
			d["state"]["ambition"]["status"] = "chosen"
			d["state"]["ambition"]["family"] = "trade"
			d["state"]["ambition"]["tier"] = "1"
		"raised snapshot":
			d["state"]["ambition"]["unlocked"]["thriving"] = "3"
		"other event":
			d["ambition_event"]["family"] = "local"
		"locked event":
			d["ambition_event"]["tier"] = "2"
			d["state"]["ambition"]["tier"] = "2"
		"two kinds":
			d["choices"] = {}
		"switched family":
			d["state"]["ambition"]["family"] = "local"
		"forged carry":
			d["state"]["ambition"]["carry"]["months"] = "1"
			d["state"]["ambition"]["carry"]["value"] = "1"
			d["state"]["ambition"]["carry"]["best"] = "1"
		"ambition key":
			d["state"]["ambition"]["bonus"] = "1"
		"envelope key":
			d["ambition"] = null
		"card first":
			d["before"] = (d["state"] as Dictionary).duplicate(true)
			d["state"]["generation"] = "1"
			d["generation"] = "1"
			d["card_event"] = {"action": "choose", "card": str(extra), "generation": "0", "hand": "0", "index": "0"}
		"run kind":
			d["run_kind"] = "p18_cards"
		"record tier":
			d["records"][1]["ambition_tier"] = "1"
		"unlocked":
			d["unlocked"]["trade"] = "3"
		_:
			return ""
	return Envelope.seal_payload(d)


func _test_round_trips(chain: Array) -> void:
	var kinds := ["opening", "decision", "card", "seal"]
	for i in chain.size():
		var state: Variant = chain[i][0]
		var outcome: Dictionary = chain[i][1]
		if i == 2 and outcome.is_empty():
			continue
		var text := _encode(state, outcome)
		var env: Variant = Codec.new("normal").decode(text)
		_check(env.is_valid(), "%s decodes: %s" % [kinds[i], env.get_errors()])
		if not env.is_valid():
			continue
		_eq(env.get_state().to_text(), state.to_text(), kinds[i] + ": exact round trip")
		var o: Dictionary = env.get_outcome()
		match kinds[i]:
			"opening":
				_check(o.is_empty(), "the opening has no outcome")
			"decision":
				_eq(o.get("ambition_event", {}).get("family"), "thriving", "the decision outcome")
			"card":
				_check(o.has("card_event"), "the card commit outcome")
			"seal":
				_check(o.has("record") and o.has("ambition"), "the Seal outcome with its Ambition report")
				_eq(o["ambition"]["after"], state.ambition_progress(), "the report's progress is the derived one")
		_check(not P18Codec.new("normal").decode(text).is_valid() and P18Codec.new("normal").decode(text).is_unsupported(),
			kinds[i] + ": the P18 codec treats a P19 file as unsupported")


func _test_store(chain: Array) -> void:
	var dir := TEST_ROOT + "/store"
	DirAccess.make_dir_recursive_absolute(dir)
	var store := Store.new(dir, null, Codec.new("normal"))
	for entry in chain:
		if entry[0].generation > 0 and (entry[1] as Dictionary).is_empty():
			continue
		var write: Variant = store.write_generation(entry[0], entry[1])
		_check(write.status == preload("res://persistence/write_result.gd").Status.COMMITTED, "write generation %d" % entry[0].generation)
	var cold := Store.new(dir, null, Codec.new("normal"))
	var recovery: Variant = cold.recover()
	_check(recovery.status == Recovery.Status.LOADED, "cold recovery loads the latest generation")
	if recovery.status == Recovery.Status.LOADED:
		_eq(recovery.envelope.get_state().to_text(), chain[3][0].to_text(), "the latest generation is the Seal")
	var p18 := Store.new(dir, null, P18Codec.new("normal"))
	_check(p18.recover().status == Recovery.Status.FAILED, "a P18 store refuses a P19 directory (no migration)")


func _test_tampering(chain: Array) -> void:
	var codec := Codec.new("normal")
	var opening := _encode(chain[0][0], {})
	var decision := _encode(chain[1][0], chain[1][1])
	var seal := _encode(chain[3][0], chain[3][1])
	_check(codec.decode(opening).is_valid() and codec.decode(decision).is_valid() and codec.decode(seal).is_valid(), "the untouched files decode")
	# A decision written as part of the opening.
	_check(not codec.decode(_reseal(opening, "decision in opening")).is_valid(), "an opening that already holds a decision is refused")
	# A raised founding snapshot is self-consistent for the codec: the
	# controller refuses it against the verified profile (test_p19_controller).
	_check(codec.decode(_reseal(opening, "raised snapshot")).is_valid(), "a raised snapshot is a well-formed opening (refused by the controller)")
	# The decision event does not produce the saved slot.
	_check(not codec.decode(_reseal(decision, "other event")).is_valid(), "a decision event that does not produce its slot is refused")
	_check(not codec.decode(_reseal(decision, "locked event")).is_valid(), "a locked tier is refused in a saved decision")
	_check(not codec.decode(_reseal(decision, "two kinds")).is_valid(), "a generation is exactly one kind")
	# A Seal whose slot changed the Ambition.
	_check(not codec.decode(_reseal(seal, "switched family")).is_valid(), "a changed Ambition after a Seal is refused")
	# (A whole consistently re-forged history, before and state alike, is the
	# P18 trust boundary: files are integrity-checked and replayed, not signed.)
	_check(not codec.decode(_reseal(seal, "forged carry")).is_valid(), "a carry without folded months is refused")
	_check(not codec.decode(_reseal(seal, "ambition key")).is_valid(), "extra Ambition keys are refused")
	_check(not codec.decode(_reseal(seal, "envelope key")).is_valid(), "extra envelope keys are refused")
	# A card commit straight after the opening (no decision).
	var view := P19M.offer_view(chain[0][0])
	_check(not codec.decode(_reseal(opening, "card first", view["cards"][0]["id"])).is_valid(), "a card commit before the decision is refused")
	var checksum := decision.replace("\"thriving\"", "\"trade\"")
	_check(not codec.decode(checksum).is_valid(), "a changed byte fails the checksum")


func _test_versions(chain: Array) -> void:
	var p18_slot: Variant = P18Slot.open_p18(0, 1, Legacy.empty_ranks(), Prog.empty_ranks())
	var errors: Array[String] = []
	var p18_text := P18Codec.new("normal").encode(p18_slot, {}, errors)
	_check(not p18_text.is_empty(), "a P18 opening encodes")
	var env: Variant = Codec.new("normal").decode(p18_text)
	_check(not env.is_valid() and env.is_unsupported(), "a P18 file is unsupported for P19 (never read or migrated)")
	errors.clear()
	_check(Codec.new("normal").encode(p18_slot, {}, errors).is_empty(), "a P18 slot is never written as P19")
	errors.clear()
	_check(P18Codec.new("normal").encode(chain[0][0], {}, errors).is_empty(), "a P19 slot is never written as P18 (its round trip fails)")
	var kind := _reseal(_encode(chain[0][0], {}), "run kind")
	_check(Codec.new("normal").decode(kind).is_unsupported(), "another run kind is unsupported")
	_check(not Codec.new("geography").decode(_encode(chain[0][0], {})).is_valid(), "another slot key is refused")


func _test_memo(chain: Array) -> void:
	var memo := StoreCodec.new("normal")
	var errors: Array[String] = []
	var text := memo.encode(chain[3][0], chain[3][1], errors)
	_check(not text.is_empty() and errors.is_empty(), "the memo codec encodes")
	var first: Variant = memo.decode(text)
	_check(first.is_valid() and memo.memo_hits == 1, "the digest read after encode reuses the verified decode")
	var second: Variant = memo.decode(text)
	_check(second.is_valid() and memo.memo_hits == 1 and not is_same(first, second), "the next identical read decodes strictly")
	var fresh := StoreCodec.new("normal")
	_check(fresh.decode(text).is_valid() and fresh.memo_hits == 0, "a cold read decodes strictly")


func _record(serial: int, score: int, family: String = "none", tier: int = 0, complete: bool = false, month: int = 0) -> Dictionary:
	var start := 1250 * 12 + 2
	return {"ambition": family, "ambition_complete": complete, "ambition_month": month, "ambition_tier": tier, "best_index": start,
		"best_points": mini(score, 50), "completed": 0, "crises": 0, "end_index": start + 9, "final_generation": 21, "final_population": 50,
		"id": "normal_run_%06d" % serial, "months": 10, "peak_development": 0, "peak_population": 60, "policy_changes": 0, "reason": "overthrown",
		"rules": ScoreRules.RULES_ID, "score": score, "serial": serial, "shortage_months": 0, "slot": "normal", "start_index": start,
		"started_generation": 0, "survived": 9}


func _records_text(records: Array) -> String:
	var book := RecordsCodec.new_book()
	book.generation = records.size()
	book.records = records
	var errors: Array[String] = []
	return RecordsCodec.new().encode(book, {}, errors)


func _test_records() -> void:
	var ok := _record(1, 420, "thriving", 1, true, 8)
	_check(RecordsCodec.p19_record_errors(ok).is_empty(), "a completed record is consistent: %s" % [RecordsCodec.p19_record_errors(ok)])
	_check(RecordsCodec.p19_record_errors(_record(2, 300)).is_empty(), "a record without an Ambition")
	_check(RecordsCodec.p19_record_errors(_record(3, 300, "trade", 2)).is_empty(), "an incomplete Ambition")
	_check(not RecordsCodec.p19_record_errors(_record(4, 300, "trade", 2, true, 10)).is_empty(), "completed in the overthrown month")
	_check(not RecordsCodec.p19_record_errors(_record(4, 300, "fame", 1)).is_empty(), "an unknown family")
	_check(not RecordsCodec.p19_record_errors(_record(4, 300, "trade", 4)).is_empty(), "tier IV")
	_check(not RecordsCodec.p19_record_errors(_record(4, 300, "none", 1)).is_empty(), "a tier without an Ambition")
	var short := _record(5, 300)
	short.erase("ambition_month")
	_check(not RecordsCodec.p19_record_errors(short).is_empty(), "every Ambition key is required")
	_check(not P18RecordsCodec.p18_record_errors(ok).is_empty(), "a P19 record is not a P18 record")
	var text := _records_text([ok, _record(2, 300)])
	_check(not text.is_empty(), "a records book encodes")
	var env: Variant = RecordsCodec.new().decode(text)
	_check(env.is_valid() and env.get_state().records.size() == 2, "and decodes")
	_check(P18RecordsCodec.new().decode(text).is_unsupported(), "the P18 records codec treats P19 records as unsupported")
	_check(_records_text([_record(2, 300), _record(1, 300)]).is_empty(), "records stay in run order")
	var forged := _reseal(text, "record tier")
	_check(not RecordsCodec.new().decode(forged).is_valid(), "a forged Ambition field is refused")


func _award(serial: int, score: int, family: String, tier: int, balance: int) -> Dictionary:
	return ProfileCodec.p19_award_entry(_record(serial, score, family, tier, family != "none", 8 if family != "none" else 0), balance)


func _test_profile() -> void:
	var e1 := _award(1, 420, "thriving", 1, 0)
	_eq([e1["lp"], e1["ambition_lp"], e1["balance"]], [5, 1, 5], "floor(420 / 100) + 1 LP")
	var e2 := _award(2, 260, "thriving", 2, 5)
	_eq([e2["lp"], e2["ambition_lp"]], [4, 2], "floor(260 / 100) + 2 LP")
	var e3 := _award(3, 90, "none", 0, 9)
	_eq([e3["lp"], e3["ambition"]], [0, "none"], "no Ambition: the score LP only")
	var folded := ProfileCodec.p19_fold([e1, e2, e3], "normal")
	_check((folded.errors as Array).is_empty(), "the ladder folds: %s" % [folded.errors])
	_eq([folded.balance, folded.ambition_lp, folded.unlocked["thriving"], folded.unlocked["trade"]], [9, 3, 3, 1], "balance, Ambition LP and unlocks")
	var early := ProfileCodec.p19_fold([_award(1, 420, "thriving", 2, 0)], "normal")
	_check(not (early.errors as Array).is_empty(), "tier II is never earned before tier I")
	var lp := e1.duplicate()
	lp["lp"] = 6
	lp["balance"] = 6
	_check(not (ProfileCodec.p19_fold([lp], "normal").errors as Array).is_empty(), "the award LP must follow from score and Ambition")
	var reward := e1.duplicate()
	reward["ambition_lp"] = 3
	reward["lp"] = 7
	reward["balance"] = 7
	_check(not (ProfileCodec.p19_fold([reward], "normal").errors as Array).is_empty(), "the Ambition reward must be its tier's")
	var purchase := ProfileCodec.p19_purchase_entry(1, "pace", 1, 5)
	_check((ProfileCodec.p19_fold([e1, purchase], "normal").errors as Array).is_empty(), "a purchase after the award")
	var forged := purchase.duplicate()
	forged["ambition"] = "trade"
	forged["ambition_tier"] = 1
	forged["ambition_lp"] = 1
	_check(not (ProfileCodec.p19_fold([e1, forged], "normal").errors as Array).is_empty(), "only an award carries an Ambition")
	var dup := ProfileCodec.p19_fold([e1, e1], "normal")
	_check(not (dup.errors as Array).is_empty(), "an award once per run")
	# The ledger file: unlocked tiers stored and checked against the fold.
	var book := ProfileCodec.p19_new_book("normal")
	book.entries = [e1, e2]
	book.generation = 2
	var errors: Array[String] = []
	var codec := ProfileCodec.new("normal")
	var text := codec.encode(book, {}, errors)
	_check(not text.is_empty() and errors.is_empty(), "the profile encodes: %s" % [errors])
	var env: Variant = codec.decode(text)
	_check(env.is_valid(), "and decodes")
	var forged_unlock := _reseal(text, "unlocked")
	_check(not codec.decode(forged_unlock).is_valid(), "stored unlocked tiers must equal the fold")
	_check(P18ProfileCodec.new("normal").decode(text).is_unsupported(), "the P18 profile codec treats a P19 profile as unsupported")
	var p18_book := P18ProfileCodec.new_book("normal")
	var p18_text := P18ProfileCodec.new("normal").encode(p18_book, {}, errors)
	_check(not p18_text.is_empty() and codec.decode(p18_text).is_unsupported(), "the P19 profile codec treats a P18 profile as unsupported")
	var practice := ProfileCodec.new("challenge")
	_check(practice.decode(text).is_unsupported(), "a Normal profile is not a practice profile")
