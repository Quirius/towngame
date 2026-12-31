extends SceneTree
## P19 Stage A controller, transaction, records and profile, headless: the
## refused P1-P18 roots, the Normal founding (region and hand and pending
## Ambition saved before anything is shown; reveal, then the Ambition, then
## cards and Seals), the decision commit (token, stale and repeated requests,
## locked tiers, irrevocable, a failed write keeping the choice open, retry,
## discard, an uncertain write reconciled, cold reopens), no abandonment
## before the first Seal, abandonment forfeiting record, award and unlock, the
## finalization of an overthrown run (record with the Ambition, one award with
## score LP + Ambition LP, the next tier unlocked for the next founding,
## idempotent on reopen), an interrupted award settled in session and on a
## cold reopen, a dropped profile re-earned from the records, a forged award
## and a forged founding snapshot refused, the Ambition Trial (fixed run, all
## Tier I, its genuine route to completion, restart, no record, no LP, no
## unlock) and a P18 slot untouched next to P19. Writes only under
## user://p19_stage_a_tests.
const P19C := preload("res://app/p19_month_controller.gd")
const P18C := preload("res://app/p18_month_controller.gd")
const P19Profile := preload("res://app/p19_profile.gd")
const P19Book := preload("res://app/p19_record_book.gd")
const P11Profile := preload("res://app/p11_profile.gd")
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Codec := preload("res://persistence/p19_generation_codec.gd")
const Store := preload("res://persistence/generation_store.gd")
const WriteResult := preload("res://persistence/write_result.gd")
const FaultIO := preload("res://tests/fault_storage_io.gd")
const RunTx := preload("res://app/run_transaction.gd")
const Market := preload("res://domain/p13_market.gd")

const TEST_ROOT := "user://p19_stage_a_tests"
const PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	_test_refused_roots()
	_test_normal()
	_test_decline_and_carry()
	_test_failed_decision()
	_test_uncertain_decision()
	_test_abandon()
	_test_finalize()
	_test_interrupted_award()
	_test_dropped_profile()
	_test_forged_books()
	_test_forged_snapshot()
	_test_trial()
	_test_p18_untouched()
	_remove_tree(TEST_ROOT)
	print("test_p19_controller: %d checks, %d failures" % [_checks, _failures])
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


func _files(path: String) -> int:
	return DirAccess.get_files_at(path).size() if DirAccess.dir_exists_absolute(path) else 0


## name -> SHA-256 of every file directly in path.
func _hashes(path: String) -> Dictionary:
	var out := {}
	if DirAccess.dir_exists_absolute(path):
		for name in DirAccess.get_files_at(path):
			out[name] = FileAccess.get_sha256(path + "/" + name)
	return out


func _fresh(name: String) -> String:
	var path := TEST_ROOT + "/" + name
	_remove_tree(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _ids(view: Dictionary) -> Array:
	var out := []
	for face in view.get("cards", []):
		out.append(face["id"])
	return out


func _pick(view: Dictionary, preferred: String = "") -> String:
	var ids := _ids(view)
	if not preferred.is_empty() and ids.has(preferred):
		return preferred
	for id in PREFERRED:
		if ids.has(id):
			return id
	return ids[0]


func _claim_all(c: Variant) -> void:
	var guard := 0
	while c.has_pending_offer() and guard < 12:
		guard += 1
		var view: Dictionary = c.get_offer_view()
		if not c.choose_card(view["token"], _pick(view)):
			_check(false, "claim a card: %s" % [c.get_card_errors()])
			return


func _test_refused_roots() -> void:
	for earlier in ["user://towngame/p18", "user://towngame/p17", "user://towngame/p16", "user://towngame/p11", "user://towngame/active_run"]:
		var c := P19C.new("normal", earlier)
		_check(not c.open(), "a P19 controller refuses the earlier root " + earlier)
	var bad := P19C.new("guild_charter", _fresh("keys"))
	_check(not bad.open(), "an unknown P19 key is refused")
	_check(_files(TEST_ROOT + "/keys/guild_charter") == 0, "nothing written for a refused key")


func _test_normal() -> void:
	var dir := _fresh("normal")
	var c := P19C.new("normal", dir)
	_check(c.open(), "P19 Normal opens")
	_eq(_files(dir + "/normal"), 1, "the opening (region, hand, pending Ambition) is written before anything is shown")
	_check(_files(dir + "/records") == 0 and _files(dir + "/profile") == 0, "no record or profile written by an opening")
	_check(c.is_region_reveal_pending() and c.has_pending_ambition(), "the reveal, then the Ambition")
	var view := c.get_ambition_view()
	_check(view.get("pending", false) and (view.get("options", []) as Array).size() == 4, "four Ambitions offered")
	_check(str(view.get("blocker", "")).contains("Begin"), "no Ambition before the reveal's Begin")
	_check(not c.choose_ambition(view["token"], "thriving", 1), "a choice before Begin is refused")
	for o in view["options"]:
		_eq([o["tiers"][0]["unlocked"], o["tiers"][1]["unlocked"]], [true, false], o["family"] + ": only Tier I open on a fresh profile")
	_check(view.has("region") and not (view["region"] as Dictionary).is_empty(), "the region shown with the choice")
	c.acknowledge_region()
	_check(c.ambition_blocker().is_empty(), "Begin allows the Ambition")
	_check(c.card_blocker().contains("Ambition"), "no card before the Ambition")
	var offer := c.get_offer_view()
	_check(not c.choose_card(offer["token"], _ids(offer)[0]), "a card before the Ambition is refused")
	_check(not c.can_seal() and not c.seal(c.get_seal_token()), "no Seal before the Ambition")
	_check(c.region_restart_blocked() and not c.start_new_run(c.get_seal_token(), true), "no abandonment before the first Seal")
	_check(not c.choose_ambition(view["token"], "thriving", 2), "a locked tier is refused")
	_check(not c.choose_ambition({"generation": 5}, "thriving", 1), "a foreign token is refused")
	_eq(_files(dir + "/normal"), 1, "refused commands write nothing")
	# Cold reopen before the decision: the same choice is still open.
	c = P19C.new("normal", dir)
	_check(c.open() and c.has_pending_ambition(), "reopens with the Ambition open")
	c.acknowledge_region()
	view = c.get_ambition_view()
	_check(c.choose_ambition(view["token"], "trade", 1), "choose Profitable net trade I")
	_eq(_files(dir + "/normal"), 2, "the decision is its own generation")
	_check(not c.has_pending_ambition() and c.get_ambition_outcome().has("ambition_event"), "decided; the decision outcome")
	_check(c.get_last_outcome().is_empty(), "no month report before the first Seal")
	_check(not c.choose_ambition(view["token"], "thriving", 1), "a repeated decision (stale token) is refused")
	_check(not c.decline_ambition({"generation": c.get_seal_token()}), "irrevocable: no later decline")
	_eq(_files(dir + "/normal"), 2, "refused decisions write nothing")
	c = P19C.new("normal", dir)
	_check(c.open(), "reopens after the decision")
	var after := c.get_ambition_view()
	_eq([after["status"], after["family"], after["tier"], after["pending"]], ["chosen", "trade", 1, false], "the decision persists")
	_check(not c.is_region_reveal_pending() or c.acknowledge_region(), "Begin again after a reopen")
	_claim_all(c)
	_check(c.can_seal(), "the Seal is allowed after the Ambition and the card")
	_check(c.seal(c.get_seal_token()), "seal the first month")
	var progress: Dictionary = c.get_ambition_view()["progress"]
	_eq(int(progress["months"]), 1, "one survived month counted")
	_check(c.get_last_outcome().has("ambition"), "the Seal report carries the Ambition")
	_eq(c.get_ambition_timeline().size(), 1, "one Chronicle timeline entry")
	_check(not c.region_restart_blocked(), "abandonment possible after the first Seal")
	_check(_files(dir + "/records") == 0 and _files(dir + "/profile") == 0, "an active run writes no record and no award")


func _test_decline_and_carry() -> void:
	var dir := _fresh("decline")
	var c := P19C.new("normal", dir)
	_check(c.open() and c.acknowledge_region(), "opens for No Ambition")
	var side := Market.choice_id("wood", "side")
	_check(c.apply_edits({side: "export"}), "an unsealed edit before the decision")
	var token := c.get_seal_token()
	_check(c.decline_ambition(c.get_ambition_view()["token"]), "No Ambition")
	_check(c.get_seal_token() != token, "a new generation")
	_eq(c.get_plan_values().get(side), "export", "the unsealed edit is carried over")
	_eq(c.get_plan_carry().get("dropped", ["missing"]), [], "nothing dropped")
	_eq(c.get_ambition_view()["status"], "declined", "declined")
	_eq(c.get_ambition_view()["progress"], A.zero_progress(), "no progress")
	_claim_all(c)
	_check(c.can_seal() and not c.seal(token), "the pre-decision token cannot seal")
	_check(c.seal(c.get_seal_token()), "the current token seals with No Ambition")


func _test_failed_decision() -> void:
	var dir := _fresh("fault")
	var io := FaultIO.new()
	var c := P19C.new("normal", dir, io)
	_check(c.open() and c.acknowledge_region(), "opens with the fault storage")
	var view := c.get_ambition_view()
	io.fail_write = true
	_check(not c.choose_ambition(view["token"], "local", 1), "a failed write does not decide")
	_check(c.get_phase() == RunTx.Phase.SAVE_FAILED, "the save failure is reported")
	_check(c.has_pending_ambition(), "the Ambition is still open in memory")
	_eq(_files(dir + "/normal"), 1, "nothing new is saved")
	_check(not c.choose_ambition(view["token"], "trade", 1), "no other decision while the failed one waits")
	io.fail_write = false
	_check(c.discard_failed_save(), "discard the failed decision")
	_check(c.has_pending_ambition(), "the choice is open again after the discard")
	_check(c.choose_ambition(c.get_ambition_view()["token"], "trade", 1), "a different decision after the discard")
	io.fail_write = true
	var offer := c.get_offer_view()
	_check(not c.choose_card(offer["token"], _ids(offer)[0]), "a failed card write after the decision")
	_check(c.get_phase() == RunTx.Phase.SAVE_FAILED, "the card save failure is reported")
	io.fail_write = false
	_check(c.retry_save(), "retry writes the same card")
	c = P19C.new("normal", dir)
	_check(c.open(), "reopens after the retry")
	_eq(c.get_ambition_view()["family"], "trade", "exactly the saved decision on disk")
	# Retry of a failed decision writes exactly that decision.
	var dir2 := _fresh("fault_retry")
	var io2 := FaultIO.new()
	var d := P19C.new("normal", dir2, io2)
	_check(d.open() and d.acknowledge_region(), "opens again with the fault storage")
	io2.fail_write = true
	_check(not d.choose_ambition(d.get_ambition_view()["token"], "specialization", 1), "a failed decision")
	io2.fail_write = false
	_check(d.retry_save(), "retry the same decision")
	_eq(d.get_ambition_view()["family"], "specialization", "the retried decision")
	_eq(_files(dir2 + "/normal"), 2, "one decision file")


func _test_uncertain_decision() -> void:
	var dir := _fresh("uncertain")
	var io := FaultIO.new()
	var c := P19C.new("normal", dir, io)
	_check(c.open() and c.acknowledge_region(), "opens for an uncertain write")
	io.rename_then_fail = true
	_check(not c.choose_ambition(c.get_ambition_view()["token"], "thriving", 1), "an uncertain decision is not shown")
	io.rename_then_fail = false
	io.fail_reads = false
	var phase := c.get_phase()
	_check(phase == RunTx.Phase.RECONCILE_REQUIRED or phase == RunTx.Phase.SAVE_FAILED, "the uncertain write needs settling")
	var settled := c.reconcile() if phase == RunTx.Phase.RECONCILE_REQUIRED else c.retry_save()
	_check(settled, "the decision is settled from storage")
	_eq(c.get_ambition_view()["family"], "thriving", "exactly one decision")
	var reopened := P19C.new("normal", dir)
	_check(reopened.open(), "cold reopen after the reconcile")
	_eq([reopened.get_ambition_view()["family"], _files(dir + "/normal")], ["thriving", 2], "one decision on disk")


func _test_abandon() -> void:
	var dir := _fresh("abandon")
	var c := P19C.new("normal", dir)
	_check(c.open() and c.acknowledge_region(), "opens to abandon")
	_check(c.choose_ambition(c.get_ambition_view()["token"], "thriving", 1), "choose an Ambition")
	_claim_all(c)
	_check(c.seal(c.get_seal_token()), "seal one month")
	var serial := int(c.get_run()["serial"])
	_check(not c.start_new_run(c.get_seal_token(), false), "an active run is only left by confirming abandonment")
	_check(c.start_new_run(c.get_seal_token(), true), "abandon")
	_eq(int(c.get_run()["serial"]), serial + 1, "a new run number")
	_check(c.has_pending_ambition(), "the new run chooses again")
	_check(_files(dir + "/records") == 0 and _files(dir + "/profile") == 0, "abandonment: no record, no award, no unlock")
	_eq(c.get_profile_view()["ambition_unlocks"], A.all_tier_one(), "nothing unlocked")


## A genuine run of serial with family tier I in memory: the Guild warm-up
## cards (then preferred ones) and the suggested plan until the Ambition is
## complete (at most 40 months), then forced political unrest until an
## overthrow. [state, outcome of the last Seal, completed].
func _terminal(serial: int, family: String, tier: int, unlocked: Dictionary, token: int = 0) -> Array:
	var slot: Variant = P19Slot.open_p19(token, serial, Legacy.empty_ranks(), Prog.empty_ranks(), unlocked)
	var d: Variant = P19M.select(slot, P19M.choose_ambition_event(P19M.ambition_token(slot), family, tier))
	if not d.is_ok():
		return []
	slot = d.get_state()
	var outcome := {}
	for phase in ["grow", "fall"]:
		for month in 40:
			while not P19M.offer_view(slot).is_empty():
				var v := P19M.offer_view(slot)
				var index: int = (slot.cards["history"] as Array).size()
				slot = P19M.choose(slot, v["token"], _pick(v, Guild.WARMUP[index] if index < Guild.WARMUP.size() else "")).get_state()
			if phase == "grow" and int(slot.ambition_progress()["complete_month"]) > 0:
				break
			var base: Variant = slot.duplicate_state()
			if phase == "fall":
				base.political = {"legitimacy": 0, "unrest": 100}
			var step: Variant = P19M.resolve(base, Guild.suggested_plan(base).freeze())
			if not step.is_ok():
				return []
			slot = step.get_state()
			outcome = step.get_outcome()
			if slot.is_finished():
				return [slot, outcome, int(slot.ambition_progress()["complete_month"]) > 0]
	return []


func _write(dir: String, state: Variant, outcome: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var write: Variant = Store.new(dir, null, Codec.new("normal")).write_generation(state, outcome)
	return write.status == WriteResult.Status.COMMITTED


func _test_finalize() -> void:
	var dir := _fresh("finalize")
	var ended := _terminal(1, "thriving", 1, A.all_tier_one())
	if ended.is_empty():
		_check(false, "an overthrown P19 run could be built")
		return
	var state: Variant = ended[0]
	_check(ended[2], "the genuine run completed Thriving population I before its overthrow (calibration sentinel)")
	_check(_write(dir + "/normal", state, ended[1]), "the terminal slot is saved")
	var c := P19C.new("normal", dir)
	_check(c.open(), "opens the ended run")
	_eq(c.get_final_state(), "saved", "record and award saved on open")
	var records := c.get_records()
	_eq(records.size(), 1, "one record")
	var record: Dictionary = records[0] if not records.is_empty() else {}
	var expected := P19Book.record_of_p19(state)
	_eq(record, expected, "the record is the terminal slot's, with its Ambition")
	_eq([record.get("ambition"), record.get("ambition_tier"), record.get("ambition_complete")], ["thriving", 1, ended[2]], "the Ambition in the record")
	var award := c.get_award()
	var lp := Legacy.award_lp(int(state.total)) + (1 if ended[2] else 0)
	_eq([award.get("lp"), award.get("ambition_lp")], [lp, 1 if ended[2] else 0], "floor(score / 100) + 1 LP")
	_eq(c.get_award_preview(), lp, "the preview is the award")
	var profile := c.get_profile_view()
	_eq([profile["balance"], profile["ambition_lp"]], [lp, 1 if ended[2] else 0], "the balance")
	_eq(profile["ambition_unlocks"]["thriving"], 2 if ended[2] else 1, "Thriving population II unlocked")
	var files := [_files(dir + "/records"), _files(dir + "/profile")]
	var reopened := P19C.new("normal", dir)
	_check(reopened.open(), "reopens the ended run")
	_eq([_files(dir + "/records"), _files(dir + "/profile")], files, "no duplicate record or award on reopen")
	_eq(reopened.get_profile_view()["balance"], lp, "the same balance")
	_check(reopened.retry_record(), "a repeated finalization is idempotent")
	_eq([_files(dir + "/records"), _files(dir + "/profile")], files, "still no duplicate")
	_check(reopened.start_new_run(reopened.get_seal_token()), "the next run starts after the award")
	reopened.acknowledge_region()
	var next := reopened.get_ambition_view()
	_eq(next["unlocked"]["thriving"], 2 if ended[2] else 1, "the next founding snapshot holds the unlock")
	if ended[2]:
		_check(reopened.choose_ambition(next["token"], "thriving", 2), "Thriving population II can be chosen")
		_eq(reopened.get_ambition_view()["reward_lp"], 2, "its reward")
	_check(not reopened.choose_ambition(next["token"], "thriving", 3), "tier III stays locked")


func _test_interrupted_award() -> void:
	var dir := _fresh("interrupted")
	var ended := _terminal(1, "thriving", 1, A.all_tier_one())
	if ended.is_empty() or not _write(dir + "/normal", ended[0], ended[1]):
		_check(false, "terminal slot for the interrupted award")
		return
	var io := FaultIO.new()
	io.before_write = func() -> void:
		if io.write_calls >= 1:
			io.fail_write = true
	var c := P19C.new("normal", dir, io)
	_check(c.open(), "opens with the award write failing")
	_eq([c.get_final_state(), _files(dir + "/records"), _files(dir + "/profile")], ["pending", 1, 0], "record saved, award pending")
	_check(not c.start_new_run(c.get_seal_token()), "no new run before the award")
	_check(c.purchase_blocker("food").contains("Save"), "no purchase before the award")
	io.before_write = Callable()
	io.fail_write = false
	_check(c.retry_record(), "the award is saved on retry")
	_eq([_files(dir + "/records"), _files(dir + "/profile")], [1, 1], "exactly one record and one award")
	# The same interruption settled by a cold reopen instead.
	var dir2 := _fresh("interrupted_cold")
	if not _write(dir2 + "/normal", ended[0], ended[1]):
		_check(false, "terminal slot again")
		return
	var io2 := FaultIO.new()
	io2.before_write = func() -> void:
		if io2.write_calls >= 1:
			io2.fail_write = true
	var first := P19C.new("normal", dir2, io2)
	first.open()
	_eq(_files(dir2 + "/profile"), 0, "the award was interrupted")
	var cold := P19C.new("normal", dir2)
	_check(cold.open(), "a cold reopen")
	_eq(cold.reconciled_awards, 1, "the missing award is earned from the saved record")
	_eq(cold.get_final_state(), "saved", "and the run is settled")
	_eq(_files(dir2 + "/profile"), 1, "one award")


func _test_dropped_profile() -> void:
	var dir := _fresh("dropped")
	var ended := _terminal(1, "thriving", 1, A.all_tier_one())
	if ended.is_empty() or not _write(dir + "/normal", ended[0], ended[1]):
		_check(false, "terminal slot for the dropped profile")
		return
	var c := P19C.new("normal", dir)
	_check(c.open(), "settles the ended run")
	var before := c.get_profile_view()
	_remove_tree(dir + "/profile")
	var reopened := P19C.new("normal", dir)
	_check(reopened.open(), "reopens with the profile gone")
	_eq(reopened.reconciled_awards, 1, "the award is re-earned from its record")
	var after := reopened.get_profile_view()
	_eq([after["balance"], after["ambition_unlocks"]], [before["balance"], before["ambition_unlocks"]], "LP and unlocks restored from the records")
	var again := P19C.new("normal", dir)
	_check(again.open() and again.reconciled_awards == 0, "nothing re-earned twice")


func _test_forged_books() -> void:
	var dir := _fresh("forged")
	var record := {"ambition": "none", "ambition_complete": false, "ambition_month": 0, "ambition_tier": 0, "best_index": 15002, "best_points": 50,
		"completed": 0, "crises": 0, "end_index": 15011, "final_generation": 21, "final_population": 50, "id": "normal_run_000001", "months": 10,
		"peak_development": 0, "peak_population": 60, "policy_changes": 0, "reason": "overthrown", "rules": preload("res://domain/p12_score.gd").RULES_ID,
		"score": 420, "serial": 1, "shortage_months": 0, "slot": "normal", "start_index": 15002, "started_generation": 0, "survived": 9}
	var book := P19Book.new(dir + "/records")
	_eq(book.append(record), P19Book.Append.ADDED, "a record without an Ambition")
	var forged := record.duplicate()
	forged["ambition"] = "thriving"
	forged["ambition_tier"] = 1
	forged["ambition_complete"] = true
	forged["ambition_month"] = 5
	var profile := P19Profile.new(dir + "/profile", "normal")
	_eq(profile.claim(forged), P11Profile.Result.ADDED, "a forged award with an Ambition the record does not hold")
	var c := P19C.new("normal", dir)
	_check(not c.open(), "an award that is not its record's award is refused (fail closed)")
	_eq(_files(dir + "/normal"), 0, "no run is created over inconsistent books")
	var dir2 := _fresh("orphan")
	var orphan := P19Profile.new(dir2 + "/profile", "normal")
	orphan.claim(record)
	_check(not P19C.new("normal", dir2).open(), "an award without its record is refused")


func _test_forged_snapshot() -> void:
	var dir := _fresh("snapshot")
	var raised: Variant = P19Slot.open_p19(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), {"local": 1, "specialization": 1, "thriving": 3, "trade": 1})
	_check(_write(dir + "/normal", raised, {}), "a well-formed opening with a raised snapshot")
	var hashes := _hashes(dir + "/normal")
	var c := P19C.new("normal", dir)
	_check(not c.open(), "a run holding tiers the profile never opened is refused")
	_check(c.get_phase() == RunTx.Phase.FAILED_CLOSED, "fail closed")
	_eq(_hashes(dir + "/normal"), hashes, "the slot is left as it is")
	var trial_dir := _fresh("snapshot_trial")
	var trial: Variant = P19Slot.open_p19(0, P19C.TRIAL_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), {"local": 2, "specialization": 1, "thriving": 1, "trade": 1})
	_check(_write(trial_dir + "/ambition_trial", trial, {}), "a Trial opening with tier II")
	_check(not P19C.new("ambition_trial", trial_dir).open(), "the Trial holds Tier I only")


func _test_trial() -> void:
	var dir := _fresh("trial")
	var c := P19C.new("ambition_trial", dir)
	_check(c.open(), "the Ambition Trial opens")
	_check(c.is_trial() and c.is_practice(), "practice")
	_eq(int(c.get_run()["serial"]), P19C.TRIAL_SERIAL, "the fixed run number")
	_check(c.has_pending_ambition() and c.is_region_reveal_pending(), "reveal and Ambition first")
	c.acknowledge_region()
	var view := c.get_ambition_view()
	_check(view["practice"], "marked practice")
	for o in view["options"]:
		_eq(o["unlocked"], 1, o["family"] + ": Tier I in the Trial")
	var first_hand := _ids(c.get_offer_view())
	_check(c.choose_ambition(view["token"], P19C.TRIAL_RECOMMENDED, 1), "choose the recommended Ambition")
	var trial := c.get_trial_view()
	_eq([trial["status"], trial["family"], trial["deadline"]], ["active", P19C.TRIAL_RECOMMENDED, P19C.TRIAL_DEADLINE], "the Trial goal")
	var seals := 0
	var cards := []
	for step in 60:
		if c.get_trial_view()["status"] != "active":
			break
		var guard := 0
		while c.has_pending_offer() and guard < 12:
			guard += 1
			var hint := c.get_trial_card_hint()
			var offer := c.get_offer_view()
			var pick := _pick(offer, str(hint.get("card", "")))
			cards.append(pick)
			if not c.choose_card(offer["token"], pick):
				_check(false, "Trial card %s" % pick)
				return
		_check(c.apply_trial_suggestion(), "the suggested plan applies")
		if not c.seal(c.get_seal_token()):
			_check(false, "Trial Seal: %s" % [c.get_errors()])
			break
		seals += 1
	var final := c.get_trial_view()
	print("p19 trial route status=%s complete_month=%d seals=%d cards=%s" % [final["status"], final["progress"]["complete_month"], seals,
		",".join(PackedStringArray(cards))])
	_eq(final["status"], "complete", "the Trial completes on the genuine route")
	_check(not c.can_seal() and not c.seal(c.get_seal_token()), "a finished Trial stops the Seal")
	_eq(c.get_award_preview(), -1, "practice earns no LP")
	for sub in ["normal", "records", "profile", "trial_records", "trial_profile"]:
		_eq(_files(dir + "/" + sub), 0, "practice writes no %s" % sub)
	_check(c.can_restart_challenge() and c.restart_challenge(c.get_seal_token()), "restart the Trial")
	_check(c.has_pending_ambition(), "the Ambition is open again")
	c.acknowledge_region()
	_eq(_ids(c.get_offer_view()), first_hand, "the same opening hand after a restart")
	var dropped := P19C.new("ambition_trial", dir)
	_check(dropped.open() and dropped.has_pending_ambition(), "a cold reopen after the restart")
	_check(not dropped.decline_ambition({"generation": 0}), "an old token is refused after the restart")
	dropped.acknowledge_region()
	_check(dropped.decline_ambition(dropped.get_ambition_view()["token"]), "No Ambition in the Trial")
	_eq(dropped.get_trial_view()["status"], "failed", "a Trial without an Ambition cannot be completed")
	_check(dropped.restart_challenge(dropped.get_seal_token()), "restart after a failed Trial")


func _test_p18_untouched() -> void:
	var root := _fresh("side_by_side")
	var p18 := P18C.new("normal", root + "/p18")
	_check(p18.open(), "a P18 Normal slot next to P19")
	p18.acknowledge_region()
	var offer := p18.get_offer_view()
	_check(p18.choose_card(offer["token"], _ids(offer)[0]), "P18 plays without any Ambition")
	var hashes := _hashes(root + "/p18/normal")
	var p19 := P19C.new("normal", root + "/p19")
	_check(p19.open() and p19.acknowledge_region(), "P19 Normal in its own root")
	_check(p19.choose_ambition(p19.get_ambition_view()["token"], "local", 1), "a P19 decision")
	_eq(_hashes(root + "/p18/normal"), hashes, "the P18 slot files are unchanged")
	var misplaced := P19C.new("normal", root + "/p18")
	_check(not misplaced.open(), "a P19 controller over P18 files fails closed (unsupported, never migrated)")
	_eq(_hashes(root + "/p18/normal"), hashes, "and leaves them as they are")
	var reverse := P18C.new("normal", root + "/p19")
	_check(not reverse.open(), "a P18 controller over P19 files fails closed")
	var p18_again := P18C.new("normal", root + "/p18")
	_check(p18_again.open() and not p18_again.has_pending_offer(), "the P18 slot reopens exactly as left")
