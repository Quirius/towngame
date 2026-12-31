extends SceneTree
## P20 Stage A controller, transaction, records and profile, headless: the
## refused P1-P19 roots; a fresh profile founding Normal with no difficulty
## or Ambition screen; the achievement gates from settled records at their
## boundaries (499 / 500 score, an Ambition completed or not), awarded again
## from the records alone; the founding order with both gates open
## (difficulty, reveal, Ambition, cards, Seals; stale, locked and repeated
## requests refused; cold reopens); a failed, retried, discarded and
## uncertain difficulty write; abandonment and practice earning nothing; the
## finalization of a genuine Hard run (record, final score x1.5, one award,
## idempotent on reopen and retry); an interrupted award and a dropped
## profile restored from the records, achievements included; forged records,
## awards and founding snapshots refused (fail closed); the Proving Ground
## practice (Hard, Tier I, its route, restarts archived not deleted, no
## record, LP or achievement); and P19 untouched next to P20. Writes only
## under user://p20_stage_a_tests.
const C := preload("res://app/p20_month_controller.gd")
const P19C := preload("res://app/p19_month_controller.gd")
const Profile := preload("res://app/p20_profile.gd")
const Book := preload("res://app/p20_record_book.gd")
const P11Profile := preload("res://app/p11_profile.gd")
const S := preload("res://domain/p20_state.gd")
const M := preload("res://domain/p20_month.gd")
const D := preload("res://domain/p20_difficulty.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Guild := preload("res://app/p18_guild_fixture.gd")
const Codec := preload("res://persistence/p20_generation_codec.gd")
const Store := preload("res://persistence/generation_store.gd")
const WriteResult := preload("res://persistence/write_result.gd")
const FaultIO := preload("res://tests/fault_storage_io.gd")
const RunTx := preload("res://app/run_transaction.gd")
const ScoreRules := preload("res://domain/p12_score.gd")
const PracticeStore := preload("res://app/p18_practice_store.gd")

const TEST_ROOT := "user://p20_stage_a_tests"
const PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	_test_refused_roots()
	_test_fresh()
	_test_gate_boundaries()
	_test_order()
	_test_failed_difficulty()
	_test_uncertain_difficulty()
	_test_abandon()
	_test_finalize_hard()
	_test_interrupted_award()
	_test_dropped_profile()
	_test_forged()
	_test_trial()
	_test_p19_untouched()
	_remove_tree(TEST_ROOT)
	print("test_p20_controller: %d checks, %d failures" % [_checks, _failures])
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


## A settled record of a run (shape-consistent; its score at its difficulty).
func _record(serial: int, base: int, level: String = "normal", ambition: String = "none", tier: int = 0) -> Dictionary:
	var start := 1250 * 12 + 2
	return {"ambition": ambition, "ambition_complete": ambition != "none", "ambition_month": 3 if ambition != "none" else 0, "ambition_tier": tier,
		"base_score": base, "best_index": start, "best_points": mini(base, 50), "completed": 0, "crises": 0, "difficulty": level, "end_index": start + 9,
		"final_generation": 21, "final_population": 50, "id": "normal_run_%06d" % serial, "months": 10, "peak_development": 0, "peak_population": 60,
		"policy_changes": 0, "reason": "overthrown", "rules": ScoreRules.RULES_ID, "score": D.final_score(level, base), "serial": serial,
		"shortage_months": 0, "slot": "normal", "start_index": start, "started_generation": 0, "survived": 9}


func _seed_records(dir: String, records: Array, awards: bool = false) -> void:
	var book := Book.new(dir + "/records")
	for r in records:
		_eq(book.append(r), Book.Append.ADDED, "seed record %s" % r["id"])
	if awards:
		var profile := Profile.new(dir + "/profile", "normal")
		for r in records:
			_eq(profile.claim(r), P11Profile.Result.ADDED, "seed award %s" % r["id"])


## The two settled runs that open both gates: run 1 earns 5 LP from its
## score (Ambitions), run 2 completes Thriving population I (Hard).
func _seed_hard(dir: String, awards: bool = false) -> void:
	_seed_records(dir, [_record(1, 500), _record(2, 200, "normal", "thriving", 1)], awards)


# --- Roots and a fresh profile ---------------------------------------------------------------

func _test_refused_roots() -> void:
	for earlier in ["user://towngame/p19", "user://towngame/p18", "user://towngame/p17", "user://towngame/p11", "user://towngame/active_run"]:
		var c := C.new("normal", earlier)
		_check(not c.open(), "a P20 controller refuses the earlier root " + earlier)
	var bad := C.new("ambition_trial", _fresh("keys"))
	_check(not bad.open(), "an unknown P20 key is refused")
	_check(_files(TEST_ROOT + "/keys/ambition_trial") == 0, "nothing written for a refused key")


func _test_fresh() -> void:
	var dir := _fresh("fresh")
	var c := C.new("normal", dir)
	_check(c.open(), "P20 Normal opens on a fresh profile")
	_eq(_files(dir + "/normal"), 1, "the opening is written before anything is shown")
	_check(_files(dir + "/records") == 0 and _files(dir + "/profile") == 0, "no record or profile written by an opening")
	var difficulty := c.get_difficulty_view()
	_eq([difficulty["level"], difficulty["pending"], difficulty["hard_open"], difficulty.has("options")], ["normal", false, false, false],
		"no difficulty screen: Normal at once")
	var ambition := c.get_ambition_view()
	_eq([ambition["locked"], ambition["pending"], ambition.has("options"), ambition["status"]], [true, false, false, "declined"], "no Ambition screen")
	_check(not c.has_pending_difficulty() and not c.has_pending_ambition(), "nothing to decide")
	_check(c.is_region_reveal_pending() and c.acknowledge_region(), "the region reveal, then Begin")
	_check(c.card_blocker().is_empty(), "then the opening card")
	_check(c.difficulty_blocker().contains("locked"), "Hard is locked")
	_check(not c.choose_difficulty({"generation": c.get_seal_token()}, "hard"), "Hard is refused")
	_check(c.ambition_blocker().contains("locked"), "the Ambitions are locked")
	_check(not c.choose_ambition({"generation": c.get_seal_token()}, "thriving", 1), "an Ambition is refused")
	_eq(_files(dir + "/normal"), 1, "refused commands write nothing")
	var profile := c.get_profile_view()
	_eq([profile["achievements"]["ambitions"], profile["achievements"]["hard"]], [false, false], "no achievement yet")
	_eq((profile["achievement_list"] as Array).size(), 2, "the Legacy Achievements list both gates")
	_check(str(profile["achievement_list"][0]["requirement"]).contains("5 Legacy Points"), "with their requirements")
	_claim_all(c)
	var token := c.get_seal_token()
	_check(c.can_seal() and c.seal(token), "the first month seals")
	_eq(c.get_seal_token(), token + 1, "one generation per Seal")
	_eq(c.get_last_outcome()["difficulty"]["level"], "normal", "the report names Normal")
	_eq(c.get_score_view()["final"], c.get_score(), "the Normal score is the Chronicle total")
	var pressure := c.get_world_pressure()
	_eq([pressure["pressure"], pressure["base_pressure"], pressure["difficulty"]], [1, 1, "normal"], "Normal World Pressure")


func _test_gate_boundaries() -> void:
	var below := _fresh("gate_499")
	_seed_records(below, [_record(1, 499)])
	var c := C.new("normal", below)
	_check(c.open(), "opens over a 499-point record")
	_eq(c.reconciled_awards, 1, "its award is earned from the record alone")
	_eq(c.get_profile_view()["achievements"]["ambitions"], false, "4 LP from the score: still locked")
	_check(not c.has_pending_ambition() and c.get_ambition_view()["locked"], "the next run has no Ambition screen")
	_eq(int(c.get_run()["serial"]), 2, "the next run number")
	var at := _fresh("gate_500")
	_seed_records(at, [_record(1, 500)])
	var d := C.new("normal", at)
	_check(d.open(), "opens over a 500-point record")
	var achieved: Dictionary = d.get_profile_view()["achievements"]
	_eq([achieved["ambitions"], achieved["ambitions_by"], achieved["hard"]], [true, 1, false], "5 LP from the score: the Ambitions, by run 1")
	_check(d.has_pending_ambition() and not d.has_pending_difficulty(), "the next run offers the Ambition, not the difficulty")
	_check(not d.get_ambition_view()["locked"], "unlocked")
	_check(not d.choose_difficulty({"generation": d.get_seal_token()}, "hard"), "Hard still refused")
	var incomplete := _fresh("gate_incomplete")
	var unfinished := _record(2, 200, "normal", "thriving", 1)
	unfinished["ambition_complete"] = false
	unfinished["ambition_month"] = 0
	_seed_records(incomplete, [_record(1, 500), unfinished])
	var e := C.new("normal", incomplete)
	_check(e.open(), "opens over an incomplete Ambition")
	_eq(e.get_profile_view()["achievements"]["hard"], false, "an incomplete Ambition opens nothing")
	var hard := _fresh("gate_hard")
	_seed_hard(hard)
	var f := C.new("normal", hard)
	_check(f.open(), "opens over a completed Tier I")
	achieved = f.get_profile_view()["achievements"]
	_eq([achieved["hard"], achieved["hard_by"]], [true, 2], "a completed Tier I opens Hard, by run 2")
	_check(f.has_pending_difficulty(), "the next run offers the difficulty first")
	var g := C.new("normal", hard)
	_check(g.open() and g.reconciled_awards == 0, "nothing awarded twice on reopen")


# --- Founding order with both gates open ------------------------------------------------------------

func _test_order() -> void:
	var dir := _fresh("order")
	_seed_hard(dir)
	var c := C.new("normal", dir)
	_check(c.open(), "opens with both gates open")
	var files := _files(dir + "/normal")
	var view := c.get_difficulty_view()
	_eq([view["pending"], (view.get("options", []) as Array).size()], [true, 2], "Normal and Hard offered")
	_check(not c.acknowledge_region(), "the region comes after the difficulty")
	_check(c.ambition_blocker().contains("difficulty"), "the Ambition comes after the difficulty")
	_check(c.card_blocker().contains("difficulty"), "so do the cards")
	_check(not c.can_seal() and not c.seal(c.get_seal_token()), "and the Seal")
	_check(c.region_restart_blocked() and not c.start_new_run(c.get_seal_token(), true), "no abandonment before the first Seal (no free reroll)")
	_check(not c.choose_difficulty({"generation": c.get_seal_token() + 1}, "hard"), "a stale token is refused")
	_check(not c.choose_difficulty({"generation": 99}, "hard"), "a foreign token is refused")
	_check(not c.choose_difficulty(view["token"], "brutal"), "an unknown level is refused")
	_eq(_files(dir + "/normal"), files, "refused commands write nothing")
	var cold := C.new("normal", dir)
	_check(cold.open() and cold.has_pending_difficulty(), "a cold reopen keeps the choice open")
	_check(cold.choose_difficulty(cold.get_difficulty_view()["token"], "hard"), "choose Hard")
	_eq(_files(dir + "/normal"), files + 1, "the decision is its own generation")
	_check(cold.get_difficulty_outcome().has("difficulty_event") and cold.get_last_outcome().is_empty(), "the decision outcome; no month report")
	_check(not cold.choose_difficulty(view["token"], "normal"), "a repeated decision (stale token) is refused")
	_check(not cold.choose_difficulty({"generation": cold.get_seal_token()}, "normal"), "irrevocable")
	var again := C.new("normal", dir)
	_check(again.open(), "reopens after the decision")
	var after := again.get_difficulty_view()
	_eq([after["level"], after["pending"], after["score_bp"], after.has("options")], ["hard", false, 15000, false], "Hard persists")
	_check(again.acknowledge_region(), "Begin")
	_check(again.has_pending_ambition() and again.ambition_blocker().is_empty(), "then the Ambition")
	_check(again.choose_ambition(again.get_ambition_view()["token"], "thriving", 1), "choose Thriving population I")
	_claim_all(again)
	_check(again.seal(again.get_seal_token()), "seal a Hard month")
	_eq(again.get_last_outcome()["difficulty"]["level"], "hard", "the report names Hard")
	_eq(again.get_score_view()["score_bp"], 15000, "the score view shows the factor")
	_eq(again.get_final_score(), again.get_score() * 3 / 2, "the final score")
	_check(_files(dir + "/records") == 2, "an active run writes no record")


func _test_failed_difficulty() -> void:
	var dir := _fresh("fault")
	_seed_hard(dir, true)
	var io := FaultIO.new()
	var c := C.new("normal", dir, io)
	_check(c.open(), "opens with the fault storage")
	var view := c.get_difficulty_view()
	io.fail_write = true
	_check(not c.choose_difficulty(view["token"], "hard"), "a failed write does not decide")
	_check(c.get_phase() == RunTx.Phase.SAVE_FAILED, "the save failure is reported")
	_check(c.has_pending_difficulty(), "the difficulty is still open")
	_check(not c.choose_difficulty(view["token"], "normal"), "no other decision while the failed one waits")
	io.fail_write = false
	_check(c.discard_failed_save(), "discard the failed decision")
	_check(c.has_pending_difficulty() and c.choose_difficulty(c.get_difficulty_view()["token"], "normal"), "a different decision after the discard")
	_eq(c.get_difficulty_view()["level"], "normal", "Normal")
	var dir2 := _fresh("fault_retry")
	_seed_hard(dir2, true)
	var io2 := FaultIO.new()
	var d := C.new("normal", dir2, io2)
	_check(d.open(), "opens again with the fault storage")
	io2.fail_write = true
	_check(not d.choose_difficulty(d.get_difficulty_view()["token"], "hard"), "a failed decision")
	io2.fail_write = false
	_check(d.retry_save(), "retry the same decision")
	_eq(d.get_difficulty_view()["level"], "hard", "the retried decision")
	var reopened := C.new("normal", dir2)
	_check(reopened.open(), "a cold reopen after the retry")
	_eq([reopened.get_difficulty_view()["level"], _files(dir2 + "/normal")], ["hard", 2], "exactly one decision on disk")


func _test_uncertain_difficulty() -> void:
	var dir := _fresh("uncertain")
	_seed_hard(dir, true)
	var io := FaultIO.new()
	var c := C.new("normal", dir, io)
	_check(c.open(), "opens for an uncertain write")
	io.rename_then_fail = true
	_check(not c.choose_difficulty(c.get_difficulty_view()["token"], "hard"), "an uncertain decision is not shown")
	io.rename_then_fail = false
	io.fail_reads = false
	var phase := c.get_phase()
	_check(phase == RunTx.Phase.RECONCILE_REQUIRED or phase == RunTx.Phase.SAVE_FAILED, "the uncertain write needs settling")
	var settled := c.reconcile() if phase == RunTx.Phase.RECONCILE_REQUIRED else c.retry_save()
	_check(settled, "the decision is settled from storage")
	_eq(c.get_difficulty_view()["level"], "hard", "exactly one decision")
	var reopened := C.new("normal", dir)
	_check(reopened.open(), "cold reopen after the reconcile")
	_eq([reopened.get_difficulty_view()["level"], _files(dir + "/normal")], ["hard", 2], "one decision on disk")


func _test_abandon() -> void:
	var dir := _fresh("abandon")
	_seed_hard(dir, true)
	var c := C.new("normal", dir)
	_check(c.open() and c.choose_difficulty(c.get_difficulty_view()["token"], "hard"), "a Hard run")
	_check(c.acknowledge_region() and c.choose_ambition(c.get_ambition_view()["token"], "thriving", 1), "with an Ambition")
	_claim_all(c)
	_check(c.seal(c.get_seal_token()), "one month sealed")
	var hashes := [_hashes(dir + "/records"), _hashes(dir + "/profile")]
	var serial := int(c.get_run()["serial"])
	_check(not c.start_new_run(c.get_seal_token(), false), "an active run is only left by confirming abandonment")
	_check(c.start_new_run(c.get_seal_token(), true), "abandon")
	_eq(int(c.get_run()["serial"]), serial + 1, "a new run number")
	_check(c.has_pending_difficulty(), "the new run chooses its difficulty again")
	_eq([_hashes(dir + "/records"), _hashes(dir + "/profile")], hashes, "abandonment: no record, no award, no achievement")
	_eq(c.get_profile_view()["balance"], 5 + 2 + 1, "the balance is the two settled runs'")


# --- Finalization ------------------------------------------------------------------------------------

## A genuine run of serial founded with gates at level, family tier: the
## Guild warm-up cards and the suggested plan for grow months, then forced
## unrest until an overthrow. [state, outcome of the last Seal].
func _terminal(serial: int, gates: Dictionary, level: String, family: String, tier: int, unlocked: Dictionary, grow: int) -> Array:
	var slot: Variant = S.open_p20(0, serial, Legacy.empty_ranks(), Prog.empty_ranks(), unlocked, gates)
	if slot == null:
		return []
	if slot.difficulty_pending():
		slot = M.select_difficulty(slot, M.difficulty_event(M.difficulty_token(slot), level)).get_state()
	if slot.ambition_pending():
		var token := M.ambition_token(slot)
		var event := M.decline_event(token) if family == "none" else M.choose_ambition_event(token, family, tier)
		slot = M.select_ambition(slot, event).get_state()
	var outcome := {}
	for month in grow + 40:
		while not M.offer_view(slot).is_empty():
			var v := M.offer_view(slot)
			var index: int = (slot.cards["history"] as Array).size()
			slot = M.choose(slot, v["token"], _pick(v, Guild.WARMUP[index] if index < Guild.WARMUP.size() else "")).get_state()
		var base: Variant = slot.duplicate_state()
		if month >= grow:
			base.political = {"legitimacy": 0, "unrest": 100}
		var step: Variant = M.resolve(base, Guild.suggested_plan(base).freeze())
		if not step.is_ok():
			return []
		slot = step.get_state()
		outcome = step.get_outcome()
		if slot.is_finished():
			return [slot, outcome]
	return []


func _write(dir: String, state: Variant, outcome: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var write: Variant = Store.new(dir, null, Codec.new("normal")).write_generation(state, outcome)
	return write.status == WriteResult.Status.COMMITTED


func _test_finalize_hard() -> void:
	var dir := _fresh("finalize")
	_seed_hard(dir)
	var ended := _terminal(3, D.open_gates(), "hard", "none", 0, {"local": 1, "specialization": 1, "thriving": 2, "trade": 1}, 18)
	if ended.is_empty():
		_check(false, "an overthrown Hard run could be built")
		return
	var state: Variant = ended[0]
	_check(_write(dir + "/normal", state, ended[1]), "the terminal Hard slot is saved")
	var c := C.new("normal", dir)
	_check(c.open(), "opens the ended Hard run")
	_eq(c.get_final_state(), "saved", "record and award saved on open")
	var record := c.get_records().back() as Dictionary
	_eq(record, Book.record_of_p20(state), "the record is the terminal slot's")
	_eq([record["difficulty"], record["base_score"], record["score"]], ["hard", state.total, int(state.total) * 3 / 2], "Hard: base and final score")
	var award := c.get_award()
	var lp := Legacy.award_lp(int(state.total) * 3 / 2)
	_eq([award.get("lp"), award.get("difficulty"), award.get("base_score"), award.get("ambition_lp")], [lp, "hard", state.total, 0],
		"one award: floor(final / 100)")
	_eq(c.get_award_preview(), lp, "the preview is the award")
	var files := [_files(dir + "/records"), _files(dir + "/profile")]
	var reopened := C.new("normal", dir)
	_check(reopened.open(), "reopens the ended run")
	_eq([_files(dir + "/records"), _files(dir + "/profile")], files, "no duplicate record or award on reopen")
	_check(reopened.retry_record(), "a repeated finalization is idempotent")
	_eq([_files(dir + "/records"), _files(dir + "/profile")], files, "still no duplicate")
	_eq(reopened.get_profile_view()["balance"], 5 + 2 + 1 + lp, "the balance")
	_check(reopened.start_new_run(reopened.get_seal_token()), "the next run starts after the award")
	_check(reopened.has_pending_difficulty(), "and offers the difficulty again")


func _test_interrupted_award() -> void:
	var ended := _terminal(3, D.open_gates(), "hard", "none", 0, {"local": 1, "specialization": 1, "thriving": 2, "trade": 1}, 12)
	if ended.is_empty():
		_check(false, "terminal slot for the interrupted award")
		return
	var dir := _fresh("interrupted")
	_seed_hard(dir, true)
	_check(_write(dir + "/normal", ended[0], ended[1]), "terminal slot saved")
	var io := FaultIO.new()
	io.before_write = func() -> void:
		if io.write_calls >= 1:
			io.fail_write = true
	var c := C.new("normal", dir, io)
	_check(c.open(), "opens with the award write failing")
	_eq([c.get_final_state(), _files(dir + "/records"), _files(dir + "/profile")], ["pending", 3, 2], "record saved, award pending")
	_check(not c.start_new_run(c.get_seal_token()), "no new run before the award")
	io.before_write = Callable()
	io.fail_write = false
	_check(c.retry_record(), "the award is saved on retry")
	_eq([_files(dir + "/records"), _files(dir + "/profile")], [3, 3], "exactly one record and one award")
	var dir2 := _fresh("interrupted_cold")
	_seed_hard(dir2, true)
	_check(_write(dir2 + "/normal", ended[0], ended[1]), "terminal slot again")
	var io2 := FaultIO.new()
	io2.before_write = func() -> void:
		if io2.write_calls >= 1:
			io2.fail_write = true
	var first := C.new("normal", dir2, io2)
	first.open()
	_eq(_files(dir2 + "/profile"), 2, "the award was interrupted")
	var cold := C.new("normal", dir2)
	_check(cold.open(), "a cold reopen")
	_eq([cold.reconciled_awards, cold.get_final_state(), _files(dir2 + "/profile")], [1, "saved", 3], "the missing award is earned from the record")


func _test_dropped_profile() -> void:
	var ended := _terminal(3, D.open_gates(), "hard", "none", 0, {"local": 1, "specialization": 1, "thriving": 2, "trade": 1}, 12)
	var dir := _fresh("dropped")
	_seed_hard(dir)
	if ended.is_empty() or not _write(dir + "/normal", ended[0], ended[1]):
		_check(false, "terminal slot for the dropped profile")
		return
	var c := C.new("normal", dir)
	_check(c.open(), "settles the ended run")
	var before := c.get_profile_view()
	_remove_tree(dir + "/profile")
	var reopened := C.new("normal", dir)
	_check(reopened.open(), "reopens with the profile gone")
	_eq(reopened.reconciled_awards, 3, "every award is re-earned from its record")
	var after := reopened.get_profile_view()
	_eq([after["balance"], after["achievements"], after["ambition_unlocks"]], [before["balance"], before["achievements"], before["ambition_unlocks"]],
		"LP, achievements and tiers restored from the records")
	var again := C.new("normal", dir)
	_check(again.open() and again.reconciled_awards == 0, "nothing re-earned twice")


# --- Forgeries -------------------------------------------------------------------------------------------

func _test_forged() -> void:
	var early := _fresh("forged_hard")
	_seed_records(early, [_record(1, 600, "hard")])
	var c := C.new("normal", early)
	_check(not c.open(), "a Hard record before Hard was opened cannot be awarded (fail closed)")
	_eq(_files(early + "/normal"), 0, "no run is created over inconsistent books")
	var ambition := _fresh("forged_ambition")
	_seed_records(ambition, [_record(1, 600, "normal", "trade", 1)])
	_check(not C.new("normal", ambition).open(), "an Ambition before the Ambitions were opened cannot be awarded")
	var mismatch := _fresh("forged_award")
	_seed_records(mismatch, [_record(1, 500)])
	var profile := Profile.new(mismatch + "/profile", "normal")
	var other := _record(1, 500)
	other["base_score"] = 600
	other["score"] = 600
	_eq(profile.claim(other), P11Profile.Result.ADDED, "an award that is not its record's")
	_check(not C.new("normal", mismatch).open(), "is refused (fail closed)")
	var snapshot := _fresh("forged_snapshot")
	var raised: Variant = S.open_p20(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.open_gates())
	_check(_write(snapshot + "/normal", raised, {}), "a well-formed opening with both gates open")
	var hashes := _hashes(snapshot + "/normal")
	var d := C.new("normal", snapshot)
	_check(not d.open() and d.get_phase() == RunTx.Phase.FAILED_CLOSED, "a run holding gates the profile never opened is refused")
	_eq(_hashes(snapshot + "/normal"), hashes, "the slot is left as it is")
	var half := _fresh("forged_ambitions")
	var amb: Variant = S.open_p20(0, 1, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), {"ambitions": true, "hard": false})
	_check(_write(half + "/normal", amb, {}), "an opening with the Ambitions open")
	_check(not C.new("normal", half).open(), "is refused on a fresh profile")


# --- Proving Ground ---------------------------------------------------------------------------------------

func _test_trial() -> void:
	var dir := _fresh("trial")
	var c := C.new("difficulty_trial", dir)
	var started := Time.get_ticks_msec()
	_check(c.open(), "the Proving Ground opens")
	_check(c.is_trial() and c.is_practice(), "practice")
	_eq(int(c.get_run()["serial"]), C.P20_TRIAL_SERIAL, "the fixed run number")
	_check(c.has_pending_difficulty() and c.is_region_reveal_pending(), "difficulty first, then the reveal")
	var trial := c.get_trial_view()
	_eq([trial["status"], (trial["objectives"] as Array).size(), trial["recommended_level"]], ["active", 3, "hard"], "three short objectives")
	_check(not c.acknowledge_region(), "no reveal before the difficulty")
	var first_hand := _ids(c.get_offer_view())
	_check(c.choose_difficulty(c.get_difficulty_view()["token"], "normal"), "Normal can be chosen")
	_eq(c.get_trial_view()["status"], "failed", "but the Proving Ground is played on Hard")
	_check(c.can_restart_challenge() and c.restart_challenge(c.get_seal_token()), "restart")
	_check(c.has_pending_difficulty(), "the difficulty is open again")
	_eq(_ids(c.get_offer_view()), first_hand, "the same opening hand")
	_check(c.choose_difficulty(c.get_difficulty_view()["token"], "hard") and c.acknowledge_region(), "Hard, then Begin")
	var view := c.get_ambition_view()
	_check(view["practice"] and view["pending"], "the Ambition, marked practice")
	for o in view["options"]:
		_eq(o["unlocked"], 1, o["family"] + ": Tier I in the Proving Ground")
	_check(c.choose_ambition(view["token"], C.P20_TRIAL_RECOMMENDED, 1), "choose the suggested Ambition")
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
				_check(false, "trial card %s" % pick)
				return
		_check(c.apply_trial_suggestion(), "the suggested plan applies")
		if not c.seal(c.get_seal_token()):
			_check(false, "trial Seal: %s" % [c.get_errors()])
			break
		seals += 1
	var final := c.get_trial_view()
	print("p20 trial route status=%s level=%s complete_month=%d seals=%d cards=%s" % [final["status"], final["level"], final["progress"]["complete_month"],
		seals, ",".join(PackedStringArray(cards))])
	_eq(final["status"], "complete", "the Proving Ground completes on Hard on the genuine route (route sentinel; Stage C verifies)")
	_check(not c.can_seal() and not c.seal(c.get_seal_token()), "a finished attempt stops the Seal")
	_eq(c.get_award_preview(), -1, "practice earns no LP")
	for sub in ["normal", "records", "profile", "trial_records", "trial_profile"]:
		_eq(_files(dir + "/" + sub), 0, "practice writes no %s" % sub)
	_eq(c.get_profile_view()["achievements"], D.no_achievements(), "practice earns no achievement")
	var restarts_at := Time.get_ticks_msec()
	for i in 6:
		_check(c.restart_challenge(c.get_seal_token()), "restart %d" % (i + 1))
	var reopen_at := Time.get_ticks_msec()
	var cold := C.new("difficulty_trial", dir)
	_check(cold.open() and cold.has_pending_difficulty(), "a cold reopen after the restarts")
	var done_at := Time.get_ticks_msec()
	print("p20 trial timing open+route_ms=%d restarts6_ms=%d cold_reopen_ms=%d" % [restarts_at - started, reopen_at - restarts_at, done_at - reopen_at])
	var active := _files(dir + "/difficulty_trial")
	var archived := _files(dir + "/difficulty_trial/" + PracticeStore.ARCHIVE)
	_check(archived > 0, "older attempts are archived")
	_eq(active + archived, cold.get_seal_token() + 1, "and none is deleted (one file per generation)")
	_check(not cold.choose_difficulty({"generation": 0}, "hard"), "an old token is refused after the restarts")
	_check(cold.choose_difficulty(cold.get_difficulty_view()["token"], "hard"), "a fresh attempt")


func _test_p19_untouched() -> void:
	var root := _fresh("side_by_side")
	var p19 := P19C.new("normal", root + "/p19")
	_check(p19.open() and p19.acknowledge_region(), "a P19 Normal slot next to P20")
	_check(p19.choose_ambition(p19.get_ambition_view()["token"], "local", 1), "P19 plays its Ambition")
	var hashes := _hashes(root + "/p19/normal")
	var p20 := C.new("normal", root + "/p20")
	_check(p20.open() and p20.acknowledge_region(), "P20 Normal in its own root")
	_claim_all(p20)
	_check(p20.seal(p20.get_seal_token()), "a P20 Seal")
	_eq(_hashes(root + "/p19/normal"), hashes, "the P19 slot files are unchanged")
	_check(not C.new("normal", root + "/p19").open(), "a P20 controller over P19 files fails closed (unsupported, never migrated)")
	_eq(_hashes(root + "/p19/normal"), hashes, "and leaves them as they are")
	_check(not P19C.new("normal", root + "/p20").open(), "a P19 controller over P20 files fails closed")
	var p19_again := P19C.new("normal", root + "/p19")
	_check(p19_again.open() and not p19_again.has_pending_ambition(), "the P19 slot reopens exactly as left")
