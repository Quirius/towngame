extends SceneTree
## P18 saves: the version 18 slot codec (the opening with its region and
## opening hand, a choice, a reroll and a Seal each its own generation and
## each recomputed on decode), tampered hands, choices, rerolls, ledgers,
## buildings, technologies, Progression snapshots, events and stocks refused,
## P16 files unsupported for the P18 codec and P18 files for the P16 codec,
## the generation store (write, recover, a conflicting second claim of the
## same generation refused) and the fresh P18 profile ledger (seven talents,
## Progression ranks 0..3 at 5/10/20 LP).
## Runs only in a disposable user directory (orchestrator); it writes only
## under user://p18_stage_a_tests and reads no P1-P16 directory.
const Slot := preload("res://domain/p18_state.gd")
const Month := preload("res://domain/p18_month.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Codec := preload("res://persistence/p18_generation_codec.gd")
const StoreCodec := preload("res://app/p18_store_codec.gd")
const ProfileCodec := preload("res://persistence/p18_profile_codec.gd")
const P16Codec := preload("res://persistence/p16_generation_codec.gd")
const P11ProfileCodec := preload("res://persistence/p11_profile_codec.gd")
const P16Slot := preload("res://domain/p16_state.gd")
const Envelope := preload("res://persistence/generation_envelope.gd")
const Store := preload("res://persistence/generation_store.gd")
const WriteResult := preload("res://persistence/write_result.gd")
const Recovery := preload("res://persistence/recovery_result.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

const TEST_ROOT := "user://p18_stage_a_tests"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_test_opening()
	_test_commits_and_seal()
	_test_tampering()
	_test_foreign_files()
	_test_store()
	_test_store_memo()
	_test_profile()
	print("test_p18_persistence: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _eq(actual: Variant, expected: Variant, label: String) -> void:
	_check(JSON.stringify(actual, "", true) == JSON.stringify(expected, "", true), "%s (expected %s, got %s)" % [label, expected, actual])


func _open(serial: int = 1) -> Variant:
	return Slot.open_p18(0, serial, Legacy.empty_ranks(), Prog.empty_ranks())


func _encode(state: Variant, outcome: Dictionary) -> String:
	var errors: Array[String] = []
	var text: String = Codec.new("normal").encode(state, outcome, errors)
	_check(not text.is_empty(), "encodes: %s" % [errors])
	return text


func _decode(text: String) -> Variant:
	return Codec.new("normal").decode(text)


func _plan(slot: Variant) -> Variant:
	var errors: Array[String] = []
	return Month.open_plan(slot, errors).freeze()


## The file text with the tamper case applied to its parsed data, re-sealed
## with a correct checksum (so only the P18 checks can refuse it).
func _resealed(text: String, case: String, extra: Variant = null) -> String:
	var data: Variant = JSON.parse_string(text)
	if not data is Dictionary:
		return ""
	var d: Dictionary = data
	match case:
		"seal over a waiting card":
			d["before"] = extra
			d["state"]["generation"] = "1"
		"opening: a swapped card in the opening hand":
			d["state"]["cards"]["offer"][0]["hands"][0][0] = extra
		"opening: an extra reroll":
			d["state"]["cards"]["ledger"]["rerolls"] = "2"
		"opening: another Progression snapshot":
			d["state"]["cards"]["progression"]["pace"] = "3"
		"opening: a free Farm":
			d["state"]["town"]["buildings"]["farm"] = "1"
			d["state"]["town"]["works"]["founded"]["farm"] = "1"
		"opening: a free technology in the inputs":
			d["state"]["town"]["fixture_inputs"]["storage_base"]["food"] = "200"
		"opening: a skipped milestone":
			d["state"]["cards"]["next_threshold"] = "60"
		"opening: no pending offer":
			d["state"]["cards"]["offer"] = []
		"choice: another card of the hand":
			var h: Array = d["before"]["cards"]["offer"][0]["hands"][1]
			d["card_event"]["card"] = h[2] if h[0] == d["card_event"]["card"] else h[0]
		"choice: a stale token":
			d["card_event"]["generation"] = "0"
		"choice: the claim erased (a free reroll)":
			d["state"]["cards"]["history"] = []
			d["state"]["cards"]["offer"] = d["before"]["cards"]["offer"]
		"choice: more food":
			d["state"]["town"]["stocks"]["food"] = str(int(str(d["state"]["town"]["stocks"]["food"])) + 1)
		"choice: more food before it":
			d["before"]["town"]["stocks"]["food"] = str(int(str(d["before"]["town"]["stocks"]["food"])) + 1)
			d["state"]["town"]["stocks"]["food"] = str(int(str(d["state"]["town"]["stocks"]["food"])) + 1)
		"choice: an event with a plan":
			d["choices"] = {}
		"reroll: the old hand kept":
			(d["state"]["cards"]["offer"][0]["hands"] as Array).pop_back()
		"reroll: a reroll that names a card":
			d["card_event"]["card"] = "farm"
		"reroll: the reroll kept":
			d["state"]["cards"]["ledger"]["rerolls"] = "1"
		_:
			return ""
	return Envelope.seal_payload(d)


## [opening, after reroll step, after choose step, after seal step].
func _chain(serial: int) -> Array:
	var slot: Variant = _open(serial)
	var rolled: Variant = Month.reroll(slot, Month.offer_token(slot))
	var r: Variant = rolled.get_state()
	var hand: Array = r.pending_offer()["hands"][1]
	var chosen: Variant = Month.choose(r, Month.offer_token(r), hand[0])
	var c: Variant = chosen.get_state()
	var sealed: Variant = Month.resolve(c, _plan(c))
	return [slot, rolled, chosen, sealed]


func _test_opening() -> void:
	var slot: Variant = _open(1)
	var text := _encode(slot, {})
	var back: Variant = _decode(text)
	_check(back.is_valid() and back.get_state().to_text() == slot.to_text(), "the opening decodes exactly")
	_check(back.is_valid() and Cards.same(back.get_state().pending_offer(), slot.pending_offer()), "with the same opening hand")
	_check(text.contains("\"envelope_version\":\"18\"") and text.contains("\"run_kind\":\"p18_cards\""), "save version 18, kind p18_cards")
	_check(text.contains("\"cards\":") and text.contains("towngame.p18_slot") and text.contains("towngame.p18_town"), "P18 slot and town formats")
	for serial in [2, 3, 40, 999]:
		var other: Variant = _open(serial)
		var t := _encode(other, {})
		_check(_decode(t).is_valid(), "run %d: the opening is saved and loaded" % serial)
	var ranked := Slot.open_p18(0, 1, {"food": 1, "preparedness": 1, "stone": 0, "wood": 0}, {"fortune": 2, "pace": 3, "rerolls": 1})
	_check(_decode(_encode(ranked, {})).is_valid(), "a ranked opening (talents and Progression) round-trips")


func _test_commits_and_seal() -> void:
	var chain := _chain(1)
	var steps := [chain[1], chain[2], chain[3]]
	var labels := ["the reroll", "the choice", "the Seal"]
	for i in steps.size():
		var step: Variant = steps[i]
		_check(step.is_ok(), labels[i] + " succeeds: %s" % [step.get_errors()])
		if not step.is_ok():
			return
		var text := _encode(step.get_state(), step.get_outcome())
		var back: Variant = _decode(text)
		_check(back.is_valid() and back.get_state().to_text() == step.get_state().to_text(), labels[i] + ": its generation decodes exactly: %s" % [
			back.get_errors()])
		_eq(back.get_state().generation, i + 1, labels[i] + ": generation %d" % (i + 1))
	var choice_text := _encode(chain[2].get_state(), chain[2].get_outcome())
	_check(choice_text.contains("\"card_event\":{") and choice_text.contains("\"choices\":null"), "a choice saves its event, no plan")
	var seal_text := _encode(chain[3].get_state(), chain[3].get_outcome())
	_check(seal_text.contains("\"card_event\":null") and seal_text.contains("\"choices\":{"), "a Seal saves its plan, no event")
	_check(_decode(seal_text).get_outcome().has("record"), "the decoded Seal recomputes its month record")
	# A Seal from the opening (a card still waiting) is never accepted.
	var errors: Array[String] = []
	var opening_dict: Dictionary = chain[0].to_dict_checked(errors)
	var forged := _resealed(seal_text, "seal over a waiting card", opening_dict)
	_check(not forged.is_empty() and not _decode(forged).is_valid(), "a Seal over a waiting card is refused")


func _test_tampering() -> void:
	var chain := _chain(2)
	var opening_text := _encode(chain[0], {})
	var choice_text := _encode(chain[2].get_state(), chain[2].get_outcome())
	var reroll_text := _encode(chain[1].get_state(), chain[1].get_outcome())
	var hand: Array = chain[0].pending_offer()["hands"][0]
	var outsider := ""
	for id in Cards.basic_ids():
		if not hand.has(id):
			outsider = id
			break
	var sources := {"opening": opening_text, "choice": choice_text, "reroll": reroll_text}
	var cases := ["opening: a swapped card in the opening hand", "opening: an extra reroll", "opening: another Progression snapshot",
		"opening: a free Farm", "opening: a free technology in the inputs", "opening: a skipped milestone", "opening: no pending offer",
		"choice: another card of the hand", "choice: a stale token", "choice: the claim erased (a free reroll)", "choice: more food",
		"choice: more food before it", "choice: an event with a plan", "reroll: the old hand kept", "reroll: a reroll that names a card",
		"reroll: the reroll kept"]
	for name in cases:
		var source: String = sources[str(name).get_slice(":", 0)]
		var text := _resealed(source, name, outsider)
		_check(not text.is_empty() and not _decode(text).is_valid(), name + " is refused")
	_check(_decode(opening_text).is_valid() and _decode(choice_text).is_valid() and _decode(reroll_text).is_valid(), "the untouched files still load")
	var broken := choice_text.replace("\"payload_sha256\":\"", "\"payload_sha256\":\"0")
	_check(not _decode(broken).is_valid(), "a wrong checksum is refused")


func _test_foreign_files() -> void:
	var p18_text := _encode(_open(1), {})
	var p16: Variant = P16Slot.open_p16("normal", 0, 1, Legacy.empty_ranks())
	var errors: Array[String] = []
	var p16_text: String = P16Codec.new("normal").encode(p16, {}, errors)
	_check(not p16_text.is_empty(), "a P16 opening encodes: %s" % [errors])
	var a: Variant = Codec.new("normal").decode(p16_text)
	_check(not a.is_valid() and a.is_unsupported(), "a P16 file is unsupported for P18")
	var b: Variant = P16Codec.new("normal").decode(p18_text)
	_check(not b.is_valid() and b.is_unsupported(), "a P18 file is unsupported for P16")
	var c: Variant = Codec.new("geography").decode(p18_text)
	_check(not c.is_valid(), "no other P18 scenario reads it")
	errors.clear()
	_check(Codec.new("normal").encode(p16, {}, errors).is_empty(), "a P16 slot is never written as P18")


func _test_store_memo() -> void:
	var memo := StoreCodec.new("normal")
	var slot: Variant = _open(1)
	var err: Array[String] = []
	var text := memo.encode(slot, {}, err)
	_check(not text.is_empty() and err.is_empty(), "strict memo encode succeeds")
	var first: Variant = memo.decode(text)
	_check(first.is_valid() and memo.memo_hits == 1, "identical encode-digest decode reuses validated envelope once")
	_check(first.get_state().to_text() == slot.to_text(), "memo state matches exact original")
	var second: Variant = memo.decode(text)
	_check(second.is_valid() and not is_same(first, second) and memo.memo_hits == 1, "later identical file decode is strict and independent")
	text = memo.encode(slot, {}, err)
	var changed := text.substr(0, text.length() - 3)
	_check(not memo.decode(changed).is_valid() and memo.memo_hits == 1, "tampered bytes never reuse memo")
	_check(memo.decode(text).is_valid() and memo.memo_hits == 1, "mismatching file consumes one-shot memo")
	var fresh := StoreCodec.new("normal")
	_check(fresh.decode(text).is_valid() and fresh.memo_hits == 0, "cold load strictly decodes")


func _test_store() -> void:
	var dir := "%s/normal_%d" % [TEST_ROOT, Time.get_ticks_usec()]
	var store := Store.new(dir, null, Codec.new("normal"))
	var chain := _chain(3)
	var opening: Variant = chain[0]
	var w0: Variant = store.write_generation(opening, {})
	_check(w0.is_committed(), "the opening is written before it is shown: %s" % [w0.errors])
	var first: Variant = store.recover()
	_check(first.status == Recovery.Status.LOADED and first.envelope.get_state().to_text() == opening.to_text(), "a cold reopen shows the same hand")
	for i in range(1, 4):
		var step: Variant = chain[i]
		var w: Variant = store.write_generation(step.get_state(), step.get_outcome())
		_check(w.is_committed(), "generation %d is written: %s" % [i, w.errors])
	var last: Variant = store.recover()
	_check(last.status == Recovery.Status.LOADED and last.envelope.get_state().to_text() == chain[3].get_state().to_text(),
		"recovery loads the newest generation")
	# A second, different claim of an already written generation is refused.
	var r: Variant = chain[1].get_state()
	var hand: Array = r.pending_offer()["hands"][1]
	var other: Variant = Month.choose(r, Month.offer_token(r), hand[1])
	if other.is_ok():
		var w2: Variant = store.write_generation(other.get_state(), other.get_outcome())
		_check(w2.status == WriteResult.Status.CONFLICT, "a different choice for the same generation conflicts")
	var again: Variant = store.write_generation(chain[2].get_state(), chain[2].get_outcome())
	_check(again.is_committed(), "rewriting the identical generation is idempotent")


func _test_profile() -> void:
	var book := ProfileCodec.new_book("normal")
	var codec := ProfileCodec.new("normal")
	var errors: Array[String] = []
	var empty_text: String = codec.encode(book, {}, errors)
	_check(not empty_text.is_empty() and codec.decode(empty_text).is_valid(), "an empty P18 profile: %s" % [errors])
	book.entries.append(ProfileCodec.award_entry({"id": "normal_run_000001", "score": 3940, "serial": 1}, 0))
	book.entries.append(ProfileCodec.purchase_entry(1, "pace", 1, 39))
	book.entries.append(ProfileCodec.purchase_entry(2, "pace", 2, 34))
	book.entries.append(ProfileCodec.purchase_entry(3, "food", 1, 24))
	book.generation = book.entries.size()
	var folded := ProfileCodec.fold(book.entries, "normal")
	_check((folded["errors"] as Array).is_empty(), "the ledger folds: %s" % [folded["errors"]])
	_eq([folded["balance"], folded["ranks"]["pace"], folded["ranks"]["food"], folded["spent"]], [19, 2, 1, 20], "39 LP, then 5 + 10 + 5 spent")
	errors.clear()
	var text: String = codec.encode(book, {}, errors)
	_check(not text.is_empty() and codec.decode(text).is_valid(), "the profile round-trips: %s" % [errors])
	_check(not ProfileCodec.purchase_blocker(folded["ranks"], folded["balance"], "pace").is_empty(), "Swift counsel rank 3 costs 20 LP; 19 is insufficient")
	_eq(ProfileCodec.purchase_blocker(folded["ranks"], 20, "pace"), "", "Swift counsel rank 3 is affordable with exactly 20 LP")
	var maxed: Dictionary = folded["ranks"].duplicate()
	maxed["pace"] = 3
	_check(not ProfileCodec.purchase_blocker(maxed, 100, "pace").is_empty(), "no rank 4")
	var over := book.entries.duplicate(true)
	over.append(ProfileCodec.award_entry({"id": "normal_run_000002", "score": 10000, "serial": 2}, 19))
	over.append(ProfileCodec.purchase_entry(5, "pace", 3, 119))
	_check((ProfileCodec.fold(over, "normal")["errors"] as Array).is_empty(), "Swift counsel rank 3 is bought")
	over.append(ProfileCodec.purchase_entry(6, "pace", 4, 99))
	_check(not (ProfileCodec.fold(over, "normal")["errors"] as Array).is_empty(), "a fourth Progression rank is refused")
	var dup := book.entries.duplicate(true)
	dup.append(ProfileCodec.award_entry({"id": "normal_run_000001", "score": 3940, "serial": 1}, 19))
	_check(not (ProfileCodec.fold(dup, "normal")["errors"] as Array).is_empty(), "a run is awarded once")
	var reset := book.entries.duplicate(true)
	reset.append(ProfileCodec.reset_entry(4))
	_check(not (ProfileCodec.fold(reset, "normal")["errors"] as Array).is_empty(), "the real profile is never reset")
	var p11: Variant = P11ProfileCodec.new("normal").decode(text)
	_check(not p11.is_valid() and p11.is_unsupported(), "a P18 profile is unsupported for P11")
	var p11_book := P11ProfileCodec.new_book("normal")
	errors.clear()
	var p11_text: String = P11ProfileCodec.new("normal").encode(p11_book, {}, errors)
	var back: Variant = codec.decode(p11_text)
	_check(not back.is_valid() and back.is_unsupported(), "a P11 profile is unsupported for P18")
	_eq(Prog.split_profile_ranks(folded["ranks"])[1], {"fortune": 0, "pace": 2, "rerolls": 0}, "the next run's Progression snapshot")
