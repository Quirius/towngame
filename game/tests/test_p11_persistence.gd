extends SceneTree
## Disposable P11 controller/persistence regressions. Run headless from game/.
## Every accessed save directory belongs to user://p11_tests/.

const Controller := preload("res://app/p11_month_controller.gd")
const P10Controller := preload("res://app/p10_month_controller.gd")
const Codec := preload("res://persistence/p11_generation_codec.gd")
const P10Codec := preload("res://persistence/p10_generation_codec.gd")
const ProfileCodec := preload("res://persistence/p11_profile_codec.gd")
const RecordsCodec := preload("res://persistence/p10_records_codec.gd")
const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const FaultIO := preload("res://tests/p11_profile_fault_io.gd")
const Profile := preload("res://app/p11_profile.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const LegacySlot := preload("res://domain/p11_state.gd")
const Challenge := preload("res://app/p11_legacy_challenge.gd")
const Replay := preload("res://app/p11_replay_diagnostic.gd")
const ChronicleReplay := preload("res://app/p10_replay_diagnostic.gd")
const P9State := preload("res://domain/p9_state.gd")
const TEST_ROOT := "user://p11_tests"
var _checks: int = 0
var _failures: int = 0
var _opening_food := 0


func _initialize() -> void:
	_opening_food = P9State.establish("normal").town.stocks["food"]
	_test_fresh_profile_and_inspect()
	_test_codec_and_tampering()
	_test_refused_and_isolated_roots()
	_test_award_once()
	_test_interrupted_award()
	_test_purchases()
	_test_runs_and_snapshots()
	_test_tampered_profile()
	_test_record_conflict()
	_test_failed_seal_keeps_carry_once()
	_test_challenge_profile()
	_remove_tree(TEST_ROOT)
	print("test_p11_persistence: %d checks, %d failures" % [_checks, _failures])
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


func _remove_tree(path: String) -> void:
	assert(path == TEST_ROOT or path.begins_with(TEST_ROOT + "/"))
	if not DirAccess.dir_exists_absolute(path):
		return
	for file in DirAccess.get_files_at(path):
		DirAccess.remove_absolute(path + "/" + file)
	for sub in DirAccess.get_directories_at(path):
		_remove_tree(path + "/" + sub)
	DirAccess.remove_absolute(path)


func _fresh(name: String) -> String:
	var path := TEST_ROOT + "/" + name
	_remove_tree(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _finals(directory: String) -> int:
	var count := 0
	if DirAccess.dir_exists_absolute(directory):
		for file in DirAccess.get_files_at(directory):
			if file.ends_with(".tgsave"):
				count += 1
	return count


func _latest_text(directory: String) -> String:
	var names := []
	for file in DirAccess.get_files_at(directory):
		if file.ends_with(".tgsave"):
			names.append(file)
	names.sort()
	return FileAccess.get_file_as_string(directory + "/" + names.back()) if not names.is_empty() else ""


func _write(path: String, text: String) -> void:
	assert(path.begins_with(TEST_ROOT + "/"))
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	var file := FileAccess.open(path, FileAccess.WRITE)
	_check(file != null, "test fixture file opens")
	if file != null:
		file.store_string(text)
		file.close()


func _opened(key: String, root: String, io: StorageIO = null) -> Controller:
	var controller := Controller.new(key, root, io)
	_check(controller.open(), "%s opens: %s" % [key, controller.get_errors()])
	return controller


## In memory: an ended P11 run of profile (P9 Normal schedule until its overthrow).
func _ended_slot(profile: String) -> Dictionary:
	var kind := Replay.make_kind(profile, Legacy.empty_ranks())
	if profile == "challenge":
		var prepared := Challenge.prepare(kind, 0, 1)
		var errors: Array[String] = []
		var step: Variant = kind.resolve(prepared.state, kind.open_plan(prepared.state, errors).freeze())
		return {"slot": step.get_state(), "outcome": step.get_outcome()}
	var slot: Variant = kind.make_initial_state()
	var outcome := {}
	var errors: Array[String] = []
	for i in ChronicleReplay.SCHEDULE_LIMIT:
		if slot.is_finished():
			break
		var plan: Variant = kind.open_plan(slot, errors)
		plan.apply_edits(Challenge.schedule_edits(slot), errors)
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			break
		slot = step.get_state()
		outcome = step.get_outcome()
	return {"slot": slot, "outcome": outcome}


var _ended_cache := {}


func _ended_dir(name: String, profile: String = "normal") -> Dictionary:
	if not _ended_cache.has(profile):
		_ended_cache[profile] = _ended_slot(profile)
	var ended: Dictionary = _ended_cache[profile]
	var root := _fresh(name)
	var store := StoreScript.new(root + "/" + profile, null, Codec.new(profile))
	_check(store.write_generation(ended.slot, ended.outcome).is_committed(), "ended %s run saved" % profile)
	_check(ended.slot.is_finished(), "the prepared run ended")
	return {"root": root, "slot": ended.slot}


func _test_fresh_profile_and_inspect() -> void:
	var root := _fresh("fresh")
	var desk := Controller.new("normal", root)
	_check(desk.inspect(), "a fresh profile inspects")
	_eq(desk.get_slot_status(), "none", "no settlement yet")
	_eq([desk.get_profile_view().balance, desk.get_profile_view().generation], [0, 0], "a fresh real profile has 0 LP")
	_check(desk.get_profile_view().awards.is_empty(), "and no awards")
	_eq([_finals(root + "/normal"), _finals(root + "/profile"), _finals(root + "/records")], [0, 0, 0], "inspecting creates no run and writes nothing")
	_check(desk.purchase_blocker("food").begins_with("Needs 5 LP"), "insufficient balance explained: " + desk.purchase_blocker("food"))
	_check(not desk.purchase("food", 0), "nothing to buy with 0 LP")
	var normal := _opened("normal", root)
	_eq([normal.get_run().serial, normal.get_baseline().stocks["food"], normal.get_baseline().month], [1, _opening_food, 1], "run 1 from the fixed opening")
	_eq(_canon(normal.get_talents()), _canon(Legacy.empty_ranks()), "with no talents")
	_eq(_finals(root + "/normal"), 1, "opening Normal creates its run")
	_eq(_finals(root + "/profile"), 0, "the profile still has no file")
	var again := Controller.new("normal", root)
	_check(again.inspect() and again.get_slot_status() == "active", "inspect sees the active run")
	_check(again.purchase_blocker("food").contains("still running"), "no purchase during an active run")


## A talented run sealed a few months in memory.
func _talented(months: int) -> Dictionary:
	var kind := Replay.make_kind("normal", {"food": 2, "preparedness": 1, "stone": 3, "wood": 1})
	var slot: Variant = kind.make_initial_state()
	var outcome := {}
	var errors: Array[String] = []
	for i in months:
		var plan: Variant = kind.open_plan(slot, errors)
		if i == 0:
			plan.apply_edits(ChronicleReplay.STEADY, errors)
		var step: Variant = kind.resolve(slot, plan.freeze())
		slot = step.get_state()
		outcome = step.get_outcome()
	return {"slot": slot, "outcome": outcome}


func _resealed(text: String, edit: Callable) -> String:
	var json := JSON.new()
	json.parse(text)
	var d: Dictionary = json.data
	edit.call(d)
	return EnvelopeScript.seal_payload(d)


func _test_codec_and_tampering() -> void:
	var codec := Codec.new("normal")
	var talented := _talented(5)
	var errors: Array[String] = []
	var text := codec.encode(talented.slot, talented.outcome, errors)
	_check(not text.is_empty(), "a talented slot encodes: %s" % [errors])
	var back: Variant = codec.decode(text)
	_check(back.is_valid(), "and decodes: %s" % [back.get_errors()])
	if not back.is_valid():
		return
	_eq(_canon(back.get_state().legacy_block()), _canon(talented.slot.legacy_block()), "the Legacy block round-trips")
	_eq(back.get_state().town.to_json_text(), talented.slot.town.to_json_text(), "the town round-trips")
	var opening: Variant = Replay.make_kind("normal", {"food": 2, "preparedness": 1, "stone": 3, "wood": 1}).make_initial_state()
	var opening_text := codec.encode(opening, {}, errors)
	_check(codec.decode(opening_text).is_valid(), "a Preparedness opening decodes")
	var cases := {
		"talent rank": func(d: Dictionary) -> void: d.legacy.talents.food = "3",
		"carry": func(d: Dictionary) -> void: d.legacy.carry.food = str(int(d.legacy.carry.food) ^ 1),
		"carry before": func(d: Dictionary) -> void: d.legacy.carry_before.food = str((int(d.legacy.carry_before.food) + 1) % 10000),
		"prepared in Normal": func(d: Dictionary) -> void: d.legacy.prepared = "1",
		"no talents": func(d: Dictionary) -> void: d.legacy.talents = {"food": "0", "preparedness": "1", "stone": "0", "wood": "0"},
		"generation": func(d: Dictionary) -> void: d.generation = "4",
	}
	for name in cases:
		var tampered := _resealed(text, cases[name])
		var decoded: Variant = codec.decode(tampered)
		_check(not decoded.is_valid() and not decoded.is_unsupported(), "tampered %s is refused" % name)
	var free_food := _resealed(opening_text, func(d: Dictionary) -> void: d.legacy.talents.preparedness = "0")
	_check(not codec.decode(free_food).is_valid(), "Preparedness Food without its rank is refused")
	var version := _resealed(text, func(d: Dictionary) -> void: d.envelope_version = "12")
	_check(codec.decode(version).is_unsupported(), "another version is unsupported")
	_check(Codec.new("challenge").decode(text).is_unsupported(), "a Normal file is not the challenge's")
	var p10 := P10Codec.new("normal")
	var p10_slot: Variant = ChronicleReplay.make_kind("normal").make_initial_state()
	var p10_text := p10.encode(p10_slot, {}, errors)
	_check(codec.decode(p10_text).is_unsupported(), "a P10 file is never read as P11")
	_check(p10.decode(p10_text).is_valid(), "and the P10 codec still reads it")


func _test_refused_and_isolated_roots() -> void:
	for bad in [P10Controller.P10_ROOT, "user://towngame/p9", "user://towngame/p11/../p10", "user://towngame"]:
		var controller := Controller.new("normal", bad)
		_check(not controller.open(), "refuses root %s" % bad)
		_eq(controller.get_phase(), Controller.Phase.FAILED_CLOSED, "fails closed for %s" % bad)
	var unknown := Controller.new("scoring", _fresh("unknown"))
	_check(not unknown.open(), "only normal and challenge profiles exist")
	# A P10 record earns no P11 Legacy: different roots, nothing imported.
	var root := _fresh("p10_records")
	var p10_book := RecordBook.new(root + "/p10/records")
	var ended: Dictionary = _ended_cache.get("normal", {})
	if ended.is_empty():
		ended = _ended_slot("normal")
		_ended_cache["normal"] = ended
	_eq(p10_book.append(RecordBook.record_of(ended.slot)), RecordBook.Append.ADDED, "a P10-style record exists")
	var desk := Controller.new("normal", root + "/p11")
	_check(desk.inspect() and desk.get_profile_view().balance == 0 and desk.get_records().is_empty(), "P11 starts with 0 LP and no records")


func _test_award_once() -> void:
	var prepared := _ended_dir("award_once")
	var root: String = prepared.root
	var total: int = prepared.slot.total
	var controller := _opened("normal", root)
	_check(controller.is_terminal(), "the ended run opens on its result")
	_eq(controller.get_final_state(), "saved", "record and award saved on open")
	_eq(controller.get_award().lp, total / 100, "award = floor(score / 100)")
	_eq(controller.get_profile_view().balance, total / 100, "balance")
	_eq(controller.get_records().size(), 1, "one record")
	for i in 3:
		var reopened := _opened("normal", root)
		_eq([reopened.get_profile_view().awards.size(), reopened.get_profile_view().balance], [1, total / 100], "reopen %d awards nothing more" % i)
		_check(reopened.retry_record(), "retrying is a no-op")
	var desk := Controller.new("normal", root)
	_check(desk.inspect(), "inspect an ended run")
	_eq([desk.get_slot_status(), desk.get_final_state(), desk.get_profile_view().awards.size()], ["ended", "saved", 1], "still one award")
	_eq(_finals(root + "/profile"), 1, "one profile generation for one award")
	var book := Profile.new(Controller.profile_directory_of("normal", root), "normal")
	_check(book.reload(), "profile reloads")
	_eq(book.claim(RecordBook.record_of(prepared.slot)), Profile.Result.ALREADY, "a duplicate claim is ALREADY")
	var forged := RecordBook.record_of(prepared.slot)
	forged.score += 100
	_eq(book.claim(forged), Profile.Result.REFUSED, "a different award for the same run is refused")
	_eq(book.balance(), total / 100, "the balance never doubles")


func _test_interrupted_award() -> void:
	var prepared := _ended_dir("interrupted")
	var root: String = prepared.root
	var total: int = prepared.slot.total
	var io := FaultIO.new()
	io.fail_profile = true
	var controller := Controller.new("normal", root, io)
	_check(controller.open(), "the ended run opens")
	_eq([controller.get_final_state(), controller.get_record_state()], ["pending", "saved"], "record saved, award pending")
	_check(not controller.start_new_run(controller.get_seal_token(), false), "no next settlement before the award")
	_check(controller.get_errors()[0].contains("not saved yet"), "the refusal is explained")
	_check(controller.purchase_blocker("food") == "Save this run's Legacy Points first.", "no purchase before the award")
	_eq(_finals(root + "/profile"), 0, "no award was written")
	io.fail_profile = false
	_check(controller.retry_record(), "the retry saves the award")
	_eq(controller.get_profile_view().balance, total / 100, "once")
	_eq(_opened("normal", root).get_profile_view().awards.size(), 1, "and only once after a reopen")
	# Uncertain promotion: the award file may exist; a reopen decides, once.
	var second := _ended_dir("uncertain")
	var uncertain := FaultIO.new()
	uncertain.profile_uncertain = true
	var first := Controller.new("normal", second.root, uncertain)
	first.open()
	_eq(first.get_final_state(), "pending", "an uncertain award is pending")
	for i in 2:
		var healthy := _opened("normal", second.root)
		_eq([healthy.get_final_state(), healthy.get_profile_view().awards.size(), healthy.get_profile_view().balance], ["saved", 1, total / 100],
			"reopen %d: exactly one award" % i)
	# A failed record write: neither record nor award; then both on reopen.
	var third := _ended_dir("record_fault")
	var records_io := FaultIO.new()
	records_io.fail_records = true
	var failed := Controller.new("normal", third.root, records_io)
	failed.open()
	_eq([failed.get_final_state(), failed.get_record_state()], ["pending", "pending"], "record pending")
	_eq(_finals(third.root + "/profile"), 0, "no award without its record")
	var fixed := _opened("normal", third.root)
	_eq([fixed.get_final_state(), fixed.get_records().size(), fixed.get_profile_view().awards.size()], ["saved", 1, 1], "both saved on reopen")


func _test_purchases() -> void:
	var prepared := _ended_dir("purchases")
	var root: String = prepared.root
	var lp: int = prepared.slot.total / 100
	_opened("normal", root)
	var desk := Controller.new("normal", root)
	_check(desk.inspect(), "Legacy screen reads the profile")
	var g: int = desk.get_profile_view().generation
	_check(desk.purchase_blocker("preparedness").is_empty(), "Preparedness 1 can be bought")
	_check(desk.purchase("preparedness", g), "buy Preparedness 1: %s" % [desk.get_purchase_errors()])
	_eq([desk.get_profile_view().balance, desk.get_profile_view().ranks.preparedness], [lp - 5, 1], "5 LP spent, rank 1")
	_check(not desk.purchase("preparedness", g), "the same request again buys nothing")
	_check(desk.get_purchase_errors()[0].contains("changed"), "a stale request is refused")
	_eq(desk.get_profile_view().balance, lp - 5, "no double spending")
	# A failed write spends nothing; the retry spends once.
	var io := FaultIO.new()
	io.fail_profile = true
	var faulty := Controller.new("normal", root, io)
	faulty.inspect()
	var g2: int = faulty.get_profile_view().generation
	_check(not faulty.purchase("food", g2), "a failed write buys nothing")
	_eq(faulty.get_profile_view().balance, lp - 5, "and spends nothing")
	io.fail_profile = false
	_check(faulty.purchase("food", g2), "the retry with the same token buys once")
	_check(not faulty.purchase("food", g2), "a third tap is stale")
	var check := Controller.new("normal", root)
	check.inspect()
	_eq([check.get_profile_view().balance, check.get_profile_view().ranks.food], [lp - 10, 1], "Food yield rank 1 for 5 LP, spent once")
	# Uncertain purchase write: the reopen tells, never twice.
	var unsure := FaultIO.new()
	unsure.profile_uncertain = true
	var u := Controller.new("normal", root, unsure)
	u.inspect()
	var g3: int = u.get_profile_view().generation
	u.purchase("food", g3)
	var after := Controller.new("normal", root)
	after.inspect()
	_eq(after.get_profile_view().ranks.food, 2, "the uncertain purchase landed once")
	_check(not after.purchase("food", g3), "and its retry is stale")
	# Prices, highest rank and insufficient balance on a standalone ledger.
	var book := Profile.new(_fresh("ranks") + "/profile", "normal")
	_eq(book.claim({"id": "normal_run_000001", "score": 15500, "serial": 1}), Profile.Result.ADDED, "155 LP")
	for rank in range(1, 6):
		_eq(book.purchase("stone", book.generation()), Profile.Result.ADDED, "stone rank %d" % rank)
	_eq([book.balance(), book.ranks().stone], [0, 5], "five ranks cost 155")
	_eq(book.purchase("stone", book.generation()), Profile.Result.REFUSED, "no sixth rank")
	_check(book.get_errors()[0] == "Highest rank reached.", "highest rank explained")
	_eq(book.purchase("wood", book.generation()), Profile.Result.REFUSED, "insufficient balance")
	_check(book.get_errors()[0] == "Needs 5 LP; you have 0.", "insufficient balance explained")
	_eq(book.claim({"id": "normal_run_000002", "score": 42, "serial": 2}), Profile.Result.ADDED, "a zero award is recorded")
	_eq([book.balance(), book.awards().size()], [0, 2], "with 0 LP")


func _test_runs_and_snapshots() -> void:
	var prepared := _ended_dir("runs")
	var root: String = prepared.root
	var controller := _opened("normal", root)
	var desk := Controller.new("normal", root)
	desk.inspect()
	_check(desk.purchase("preparedness", desk.get_profile_view().generation), "buy Preparedness")
	_check(desk.purchase("food", desk.get_profile_view().generation), "buy Food yield")
	# Opening Legacy created no run: the ended run is still the slot.
	_check(Controller.new("normal", root).inspect(), "reinspect")
	_eq(_finals(root + "/normal"), 1, "the Legacy screen never started a run")
	controller = _opened("normal", root)
	_check(controller.start_new_run(controller.get_seal_token(), false), "start the next settlement: %s" % [controller.get_errors()])
	_eq([controller.get_run().serial, controller.get_baseline().stocks["food"]], [2, _opening_food + 5], "run 2 opens with 5 more Food")
	_eq(_canon(controller.get_talents()), _canon({"food": 1, "preparedness": 1, "stone": 0, "wood": 0}), "the run's snapshot")
	_check(controller.seal(controller.get_seal_token()), "seal month 1")
	var during := Controller.new("normal", root)
	during.inspect()
	_check(not during.purchase("wood", during.get_profile_view().generation), "no purchase while run 2 is active")
	var reopened := _opened("normal", root)
	_eq(_canon(reopened.get_talents()), _canon({"food": 1, "preparedness": 1, "stone": 0, "wood": 0}), "the snapshot never changes")
	_eq(reopened.get_baseline().month, 2, "the run continues")
	_check(not reopened.start_new_run(reopened.get_seal_token(), false), "an active run is not replaced without abandonment")
	var awards: int = reopened.get_profile_view().awards.size()
	_check(reopened.start_new_run(reopened.get_seal_token(), true), "abandon run 2")
	_eq([reopened.get_run().serial, reopened.get_records().size(), reopened.get_profile_view().awards.size()], [3, 1, awards], "abandoning earns no record and no LP")


func _test_tampered_profile() -> void:
	var prepared := _ended_dir("tampered")
	var root: String = prepared.root
	_opened("normal", root)
	var directory := Controller.profile_directory_of("normal", root)
	var text := _latest_text(directory)
	for edit in [func(d: Dictionary) -> void: d.balance = "999", func(d: Dictionary) -> void: d.ranks.food = "5",
			func(d: Dictionary) -> void: d.entries[0].lp = "999"]:
		var root2 := _fresh("tampered_copy")
		var store := StoreScript.new(root2 + "/normal", null, Codec.new("normal"))
		store.write_generation(prepared.slot, _ended_cache["normal"].outcome)
		RecordBook.new(root2 + "/records").append(RecordBook.record_of(prepared.slot))
		_write(root2 + "/profile/" + StoreScript.final_name(1), _resealed(text, edit))
		var controller := Controller.new("normal", root2)
		_check(not controller.open(), "a tampered profile fails closed")
		_check(not Controller.new("normal", root2).inspect(), "and the Legacy screen refuses it")
	# An award without its record.
	var orphan := _fresh("orphan")
	var book := Profile.new(orphan + "/profile", "normal")
	book.claim({"id": "normal_run_000001", "score": 900, "serial": 1})
	var controller := Controller.new("normal", orphan)
	_check(not controller.open(), "an award without a record fails closed")
	_check(controller.get_errors()[0].contains("award without its run record"), "explained")


func _test_record_conflict() -> void:
	var prepared := _ended_dir("conflict")
	var root: String = prepared.root
	var other := RecordBook.record_of(prepared.slot)
	other.score += 1
	other.best_points = mini(other.best_points, other.score)
	_eq(RecordBook.new(root + "/records").append(other), RecordBook.Append.ADDED, "a different record with the same id exists")
	var controller := Controller.new("normal", root)
	controller.open()
	_eq(controller.get_final_state(), "pending", "a duplicate run id never awards")
	_eq(_finals(root + "/profile"), 0, "nothing written to the profile")


func _test_failed_seal_keeps_carry_once() -> void:
	var root := _fresh("seal_fault")
	var book := Profile.new(root + "/profile", "normal")
	RecordBook.new(root + "/records").append(RecordBook.record_of(_ended_cache["normal"].slot))
	book.claim(RecordBook.record_of(_ended_cache["normal"].slot))
	book.purchase("food", book.generation())
	var io := FaultIO.new()
	var controller := Controller.new("normal", root, io)
	_check(controller.open(), "a talented run opens")
	_eq(controller.get_talents().food, 1, "with Food yield 1")
	controller.set_assignment("food", 12)
	var expected := Legacy.carry_after(controller.get_forecast().get_record(), controller.get_talents(), controller.get_carry())
	io.fail_write = true
	_check(not controller.seal(controller.get_seal_token()), "the Seal's write fails")
	_eq(_canon(controller.get_carry()), _canon(Legacy.zero_carry()), "the committed carry is unchanged")
	io.fail_write = false
	_check(controller.retry_save(), "the same result is saved on retry")
	_eq(_canon(controller.get_carry()), _canon(expected), "the carry is committed exactly once")
	_eq(_canon(_opened("normal", root).get_carry()), _canon(expected), "and survives a reopen")


func _test_challenge_profile() -> void:
	var root := _fresh("challenge")
	var challenge := _opened("challenge", root)
	_check(challenge.is_prepared_turn(), "the Legacy challenge opens on its prepared turn")
	_check(challenge.get_run().months > 0 and challenge.get_score() > 0, "with scored history")
	_eq(_finals(root + "/challenge"), 1, "its prepared start is one generation")
	_eq([_finals(root + "/normal"), _finals(root + "/profile"), _finals(root + "/records")], [0, 0, 0], "the real profile is untouched")
	var reopened := _opened("challenge", root)
	_eq(reopened.get_seal_token(), challenge.get_seal_token(), "a reopen continues the same start")
	_check(reopened.seal(reopened.get_seal_token()), "seal the prepared plan")
	_eq(reopened.get_run().status, "overthrown", "the prepared Seal ends the run")
	_eq(reopened.get_final_state(), "saved", "practice record and award saved")
	var lp: int = reopened.get_score() / 100
	_eq(reopened.get_profile_view().balance, lp, "practice LP")
	_eq([_finals(root + "/profile"), _finals(root + "/records")], [0, 0], "never a real record or LP")
	_eq([_finals(root + "/challenge_profile"), _finals(root + "/challenge_records")], [1, 1], "only practice files")
	_eq(_opened("challenge", root).get_profile_view().awards.size(), 1, "exactly one award on reopen")
	var desk := Controller.new("challenge", root)
	_check(desk.inspect() and desk.purchase("preparedness", desk.get_profile_view().generation), "spend 5 practice LP on Preparedness")
	_eq(desk.get_profile_view().balance, lp - 5, "5 LP spent")
	var next := _opened("challenge", root)
	_check(next.start_new_run(next.get_seal_token(), false), "start the next practice settlement")
	_eq([next.get_run().serial, next.get_baseline().stocks["food"], next.is_prepared_turn()], [2, _opening_food + 5, false], "with 5 more Food")
	var real := Controller.new("normal", root)
	_check(real.inspect() and real.get_profile_view().balance == 0, "the real profile still has 0 LP")
	_check(next.restart_challenge(next.get_seal_token()), "restart the challenge")
	_eq([next.get_run().serial, next.is_prepared_turn(), next.get_profile_view().balance, _canon(next.get_profile_view().ranks)],
		[3, true, 0, _canon(Legacy.empty_ranks())], "a fresh practice profile and the prepared start")
	_eq(_canon(next.get_talents()), _canon(Legacy.empty_ranks()), "the prepared start has no talents")
	_check(not next.restart_challenge(next.get_seal_token() - 1), "a stale restart does nothing")
