extends SceneTree
## P21 persistence (persistence/p21_generation_codec.gd, p21_records_codec.gd,
## p21_profile_codec.gd, app/p21_store_codec.gd): a genuine chain of a run that
## founds its Church (the opening, card commits, Seals, the Church card, a
## subsidy commit and Church Seals) round-tripped byte for byte; the store
## (write, cold recovery); tampering (a forged treasury, credibility, status or
## subsidy, a foreign event, two kinds, a foreign version or kind); the P20 and
## P21 codecs refusing each other's files; the memo; the P21 records and
## profile ledgers (P20's rules under their own identity). Writes only under
## user://p21_persistence_tests.
const S := preload("res://domain/p21_state.gd")
const M := preload("res://domain/p21_month.gd")
const K := preload("res://domain/p21_cards.gd")
const C := preload("res://domain/p21_church.gd")
const P18 := preload("res://domain/p18_cards.gd")
const D := preload("res://domain/p20_difficulty.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Codec := preload("res://persistence/p21_generation_codec.gd")
const P20Codec := preload("res://persistence/p20_generation_codec.gd")
const P20S := preload("res://domain/p20_state.gd")
const StoreCodec := preload("res://app/p21_store_codec.gd")
const RecordsCodec := preload("res://persistence/p21_records_codec.gd")
const P20RecordsCodec := preload("res://persistence/p20_records_codec.gd")
const ProfileCodec := preload("res://persistence/p21_profile_codec.gd")
const P20ProfileCodec := preload("res://persistence/p20_profile_codec.gd")
const Envelope := preload("res://persistence/generation_envelope.gd")
const Store := preload("res://persistence/generation_store.gd")
const Recovery := preload("res://persistence/recovery_result.gd")
const WriteResult := preload("res://persistence/write_result.gd")
const ScoreRules := preload("res://domain/p12_score.gd")

const TEST_ROOT := "user://p21_persistence_tests"
const ORDER := ["church", "chapter_house", "almshouse", "cottages", "farm", "granary", "market", "logging_camp"]
const SEARCH_SERIALS := 100
const FOUNDING_INDEX_MAX := 7
const MONTHS_MAX := 60

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	var chain := _church_chain()
	if chain.size() >= 6:
		_test_round_trips(chain)
		_test_store(chain)
		_test_tampering(chain)
		_test_versions(chain)
		_test_memo(chain)
	else:
		_check(false, "the Church chain could not be built")
	_test_records()
	_test_profile()
	_remove_tree(TEST_ROOT)
	print("test_p21_persistence: %d checks, %d failures" % [_checks, _failures])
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


func _pick(hand: Array) -> String:
	for id in ORDER:
		if hand.has(id):
			return id
	return str(hand[0])


## True when the seeded hands of run serial offer the Church by offer index
## FOUNDING_INDEX_MAX with the chooser (no economy enters a draw).
func _founds_early(serial: int) -> bool:
	var region := Geo.region_for_run(serial)
	var block := K.open_block(serial, region, Prog.empty_ranks(), S.opening_population())
	var errors: Array[String] = []
	var month := 1
	while (block["history"] as Array).size() < FOUNDING_INDEX_MAX:
		if P18.pending(block).is_empty():
			month += 1
			block = K.after_month(block, serial, region, int(block["next_threshold"]), month)
			continue
		var hand: Array = (P18.pending(block)["hands"] as Array).back()
		var pick := _pick(hand)
		if pick == "church":
			return true
		block = K.choose(block, serial, region, pick, month, errors)["block"]
	return false


## [[state, outcome] ...] of a genuine run that founds its Church: the
## opening, every card commit and Seal, the Church card, one subsidy commit
## and two Church Seals.
func _church_chain() -> Array:
	var serial := 0
	for s in range(1, SEARCH_SERIALS + 1):
		if _founds_early(s):
			serial = s
			break
	if serial == 0:
		return []
	var slot: Variant = S.open_p21(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.closed_gates())
	var out := [[slot, {}]]
	var church_seals := 0
	var subsidy := false
	for month in MONTHS_MAX:
		while not M.offer_view(slot).is_empty():
			var view := M.offer_view(slot)
			var ids := []
			for face in view["cards"]:
				ids.append(face["id"])
			var step: Variant = M.choose(slot, view["token"], _pick(ids))
			if not step.is_ok():
				return []
			slot = step.get_state()
			out.append([slot, step.get_outcome()])
		if slot.is_finished():
			break
		if slot.church_founded() and church_seals >= 1 and not subsidy and int(slot.town.stocks["coin"]) >= 1:
			var changed: Variant = M.set_subsidy(slot, M.subsidy_event(M.church_token(slot), 1))
			if not changed.is_ok():
				return []
			subsidy = true
			slot = changed.get_state()
			out.append([slot, changed.get_outcome()])
		var sealed: Variant = M.resolve(slot, Guild.suggested_plan(slot).freeze())
		if not sealed.is_ok():
			return []
		slot = sealed.get_state()
		out.append([slot, sealed.get_outcome()])
		if slot.church_founded():
			church_seals += 1
		if subsidy and church_seals >= 3:
			break
	print("test_p21_persistence: chain run=%d generations=%d church_seals=%d subsidy=%s" % [serial, out.size(), church_seals, str(subsidy)])
	return out if church_seals >= 1 else []


func _find(chain: Array, key: String) -> Array:
	for entry in chain:
		var outcome: Dictionary = entry[1]
		match key:
			"church card":
				if outcome.has("card_event") and str(outcome["card_event"]["card"]) == "church":
					return entry
			"subsidy":
				if outcome.has("church_event"):
					return entry
			"church seal":
				if outcome.has("choices") and not (outcome["church"] as Dictionary).is_empty():
					return entry
			"plain seal":
				if outcome.has("choices"):
					return entry
	return []


func _encode(state: Variant, outcome: Dictionary) -> String:
	var errors: Array[String] = []
	var text := Codec.new("normal").encode(state, outcome, errors)
	_check(not text.is_empty() and errors.is_empty(), "encode generation %d: %s" % [state.generation, errors])
	return text


func _reseal(text: String, case: String) -> String:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return ""
	var d: Dictionary = data
	match case:
		"treasury":
			d["state"]["church"]["treasury"] = str(int(d["state"]["church"]["treasury"]) + 4)
			d["state"]["church"]["totals"]["tithes"] = str(int(d["state"]["church"]["totals"]["tithes"]) + 4)
		"credibility":
			d["state"]["church"]["credibility"] = str(int(d["state"]["church"]["credibility"]) + 1)
		"status":
			d["state"]["church"]["status"] = "controlled"
			d["state"]["church"]["controlled"] = d["state"]["church"]["founded"]
		"amount":
			d["church_event"]["amount"] = str(int(d["church_event"]["amount"]) + 1)
		"subsidy":
			d["state"]["church"]["subsidy"] = str(int(d["state"]["church"]["subsidy"]) + 1)
		"lord coin":
			d["state"]["town"]["stocks"]["coin"] = str(int(d["state"]["town"]["stocks"]["coin"]) + 1)
		"two kinds":
			d["choices"] = {}
		"church key":
			d["state"]["church"]["piety"] = "0"
		"envelope key":
			d["faith"] = null
		"run kind":
			d["run_kind"] = "p20_difficulty"
		"version":
			d["envelope_version"] = "20"
		"record score":
			d["records"][0]["score"] = str(int(d["records"][0]["score"]) + 1)
		"identity":
			d["run_id"] = "p20-legacy-normal"
		_:
			return ""
	return Envelope.seal_payload(d)


func _test_round_trips(chain: Array) -> void:
	var codec := Codec.new("normal")
	var ok := true
	for entry in chain:
		var state: Variant = entry[0]
		var text := _encode(state, entry[1])
		var back: Variant = codec.decode(text)
		if not back.is_valid():
			_check(false, "decode generation %d: %s" % [state.generation, back.errors])
			ok = false
			continue
		ok = ok and back.get_state().to_text() == state.to_text()
		ok = ok and JSON.stringify(back.get_outcome(), "", true) == JSON.stringify(entry[1], "", true)
		ok = ok and _encode(back.get_state(), back.get_outcome()) == text
	_check(ok, "every generation round-trips byte for byte (%d)" % chain.size())
	_check(not _find(chain, "church card").is_empty(), "the chain holds the Church card commit")
	_check(not _find(chain, "subsidy").is_empty(), "and a subsidy commit")
	_check(not _find(chain, "church seal").is_empty(), "and a Seal with its Church month")


func _test_store(chain: Array) -> void:
	var dir := TEST_ROOT + "/store"
	DirAccess.make_dir_recursive_absolute(dir)
	var store := Store.new(dir, null, Codec.new("normal"))
	var all := true
	for entry in chain:
		all = all and store.write_generation(entry[0], entry[1]).status == WriteResult.Status.COMMITTED
	_check(all, "every generation is written")
	var recovery: Variant = Store.new(dir, null, Codec.new("normal")).recover()
	_check(recovery.status == Recovery.Status.LOADED, "a cold store loads the latest generation")
	if recovery.status == Recovery.Status.LOADED:
		_eq(recovery.envelope.get_state().to_text(), chain.back()[0].to_text(), "the latest Church Seal")
		_check(not (recovery.envelope.get_outcome()["church"] as Dictionary).is_empty(), "its outcome replays the Church month")


func _test_tampering(chain: Array) -> void:
	var codec := Codec.new("normal")
	var church_card := _find(chain, "church card")
	var subsidy := _find(chain, "subsidy")
	var seal := _find(chain, "church seal")
	if church_card.is_empty() or subsidy.is_empty() or seal.is_empty():
		_check(false, "the tamper generations")
		return
	var founding := _encode(church_card[0], church_card[1])
	_check(codec.decode(founding).is_valid(), "the genuine founding commit")
	for case in ["credibility", "status", "church key", "lord coin"]:
		_check(not codec.decode(_reseal(founding, case)).is_valid(), "founding commit: a forged %s is refused" % case)
	var change := _encode(subsidy[0], subsidy[1])
	_check(codec.decode(change).is_valid(), "the genuine subsidy commit")
	for case in ["amount", "subsidy", "two kinds", "envelope key"]:
		_check(not codec.decode(_reseal(change, case)).is_valid(), "subsidy commit: a forged %s is refused" % case)
	var sealed := _encode(seal[0], seal[1])
	_check(codec.decode(sealed).is_valid(), "the genuine Church Seal")
	for case in ["treasury", "credibility", "lord coin", "subsidy"]:
		_check(not codec.decode(_reseal(sealed, case)).is_valid(), "Church Seal: a forged %s is refused" % case)


func _test_versions(chain: Array) -> void:
	var p21 := _encode(chain[0][0], {})
	var p20_envelope: Variant = P20Codec.new("normal").decode(p21)
	_check(not p20_envelope.is_valid() and p20_envelope.is_unsupported(), "a P21 file is unsupported for the P20 codec")
	var s0: Variant = P20S.open_p20(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.closed_gates())
	var errors: Array[String] = []
	var p20 := P20Codec.new("normal").encode(s0, {}, errors)
	var back: Variant = Codec.new("normal").decode(p20)
	_check(not back.is_valid() and back.is_unsupported(), "a P20 file is unsupported for the P21 codec")
	_check(not Codec.new("normal").decode(_reseal(p21, "run kind")).is_valid(), "a foreign run kind")
	_check(not Codec.new("normal").decode(_reseal(p21, "version")).is_valid(), "a foreign version")
	errors.clear()
	_eq(Codec.new("normal").encode(s0, {}, errors), "", "a P20 slot is never encoded as P21")
	errors.clear()
	_eq(P20Codec.new("normal").encode(chain[0][0], {}, errors), "", "a P21 slot is never encoded by the P20 codec as P20")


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


# --- Records and profile ------------------------------------------------------------------------

func _record(serial: int, base: int, level: String, ambition: String = "none", tier: int = 0) -> Dictionary:
	return {"ambition": ambition, "ambition_complete": ambition != "none", "ambition_month": 3 if ambition != "none" else 0, "ambition_tier": tier,
		"base_score": base, "best_index": 15002, "best_points": mini(base, 50), "completed": 0, "crises": 0, "difficulty": level, "end_index": 15011,
		"final_generation": 21, "final_population": 50, "id": "normal_run_%06d" % serial, "months": 10, "peak_development": 0, "peak_population": 60,
		"policy_changes": 0, "reason": "overthrown", "rules": ScoreRules.RULES_ID, "score": D.final_score(level, base), "serial": serial,
		"shortage_months": 0, "slot": "normal", "start_index": 15002, "started_generation": 0, "survived": 9}


func _test_records() -> void:
	var book := RecordsCodec.new_book()
	book.records = [_record(1, 520, "normal"), _record(2, 300, "normal", "thriving", 1)]
	book.generation = 2
	var errors: Array[String] = []
	var text := RecordsCodec.new().encode(book, {}, errors)
	_check(not text.is_empty(), "a P21 records book encodes: %s" % [errors])
	var back: Variant = RecordsCodec.new().decode(text)
	_check(back.is_valid() and (back.get_state().records as Array).size() == 2, "and decodes")
	_check(not RecordsCodec.new().decode(_reseal(text, "record score")).is_valid(), "a tampered final score is refused")
	var p20: Variant = P20RecordsCodec.new().decode(text)
	_check(not p20.is_valid() and p20.is_unsupported(), "P21 records are unsupported for P20")
	var p20_text := P20RecordsCodec.new().encode(book, {}, errors)
	var mine: Variant = RecordsCodec.new().decode(p20_text)
	_check(not mine.is_valid() and mine.is_unsupported(), "P20 records are unsupported for P21")


func _test_profile() -> void:
	var entries := []
	var balance := 0
	for r in [_record(1, 520, "normal"), _record(2, 300, "normal", "thriving", 1)]:
		var e := ProfileCodec.p20_award_entry(r, balance)
		balance = e["balance"]
		entries.append(e)
	var book := ProfileCodec.p21_new_book("normal")
	_eq(book.run_id, "p21-legacy-normal", "the P21 profile identity")
	book.entries = entries
	book.generation = entries.size()
	var errors: Array[String] = []
	var text := ProfileCodec.new("normal").encode(book, {}, errors)
	_check(not text.is_empty(), "the P21 profile encodes: %s" % [errors])
	var back: Variant = ProfileCodec.new("normal").decode(text)
	_check(back.is_valid(), "and decodes")
	if back.is_valid():
		_eq(back.get_state().run_id, "p21-legacy-normal", "with its own identity")
	_check(not ProfileCodec.new("normal").decode(_reseal(text, "identity")).is_valid(), "a P20 identity is refused")
	var p20: Variant = P20ProfileCodec.new("normal").decode(text)
	_check(not p20.is_valid() and p20.is_unsupported(), "a P21 profile is unsupported for P20")
	var p20_book := P20ProfileCodec.p20_new_book("normal")
	p20_book.entries = entries
	p20_book.generation = entries.size()
	var p20_text := P20ProfileCodec.new("normal").encode(p20_book, {}, errors)
	var mine: Variant = ProfileCodec.new("normal").decode(p20_text)
	_check(not mine.is_valid() and mine.is_unsupported(), "a P20 profile is unsupported for P21")
	var stale := ProfileCodec.p21_new_book("normal")
	stale.run_id = "p20-legacy-normal"
	stale.entries = entries
	stale.generation = entries.size()
	errors.clear()
	_eq(ProfileCodec.new("normal").encode(stale, {}, errors), "", "a ledger with the P20 identity is never written as P21")
