extends SceneTree
## P18 Stage B controller, transaction, records and profile, headless: the
## P18 Normal opening (region and opening hand saved before anything is
## shown), the reveal before any card, no abandonment before the first Seal,
## the atomic reroll and choice commits (tokens, stale and repeated requests,
## a failed write keeping the previous state, retry), the Seal refused while a
## card waits, cold reopens restoring the same hand, rerolls and the last
## Seal's report, the town effect of a claimed card, the Charter Year (fixed
## run number, same hands after a restart, no record, no award, its own
## directories) and the P18 profile (seven talents, P18-only ledger, the P11
## reader refusing it). Writes only under user://p18_stage_b_tests.
const P18C := preload("res://app/p18_month_controller.gd")
const P18Profile := preload("res://app/p18_profile.gd")
const P11Profile := preload("res://app/p11_profile.gd")
const P18Book := preload("res://app/p18_record_book.gd")
const P18Cards := preload("res://domain/p18_cards.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")
const FaultIO := preload("res://tests/fault_storage_io.gd")
const RunTx := preload("res://app/run_transaction.gd")
const Market := preload("res://domain/p13_market.gd")

const TEST_ROOT := "user://p18_stage_b_tests"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	_test_refused_roots()
	_test_normal()
	_test_failed_write()
	_test_view_cache()
	_test_plan_carry()
	_test_charter()
	_test_charter_failed_preparation()
	_test_practice_archive()
	_test_profile()
	_remove_tree(TEST_ROOT)
	print("test_p18_controller: %d checks, %d failures" % [_checks, _failures])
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


func _fresh(name: String) -> String:
	var path := TEST_ROOT + "/" + name
	_remove_tree(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


## The card faces and controls of an offer view, without the blocker (which
## follows the session's reveal state).
func _hand(view: Dictionary) -> Dictionary:
	var copy := view.duplicate(true)
	copy.erase("blocker")
	return copy


func _ids(view: Dictionary) -> Array:
	var out := []
	for face in view.get("cards", []):
		out.append(face["id"])
	return out


func _test_refused_roots() -> void:
	# Refused before any storage access: nothing under these roots is read or written.
	for earlier in ["user://towngame/p17", "user://towngame/p16", "user://towngame/p15", "user://towngame/p10", "user://towngame/active_run"]:
		var c := P18C.new("normal", earlier)
		_check(not c.open(), "a P18 controller refuses the earlier root " + earlier)
	var bad := P18C.new("geography", _fresh("keys"))
	_check(not bad.open(), "an unknown P18 key is refused")
	_check(_files(TEST_ROOT + "/keys/geography") == 0, "nothing written for a refused key")


func _test_normal() -> void:
	var dir := _fresh("normal")
	var c := P18C.new("normal", dir)
	_check(c.open(), "P18 Normal opens")
	_check(_files(dir + "/normal") == 1, "the opening generation (region and hand) is written before anything is shown")
	_check(_files(dir + "/records") == 0 and _files(dir + "/profile") == 0, "no record or profile written by an opening")
	_check(c.is_region_reveal_pending(), "the region reveal comes first")
	var run := c.get_run()
	_eq(c.get_region_view()["archetype"], Geo.region_for_run(int(run["serial"]))["archetype"], "the run's region")
	var view := c.get_offer_view()
	_check(view.size() > 0 and (view["cards"] as Array).size() == 3, "the opening offer holds three cards")
	_check(int(view.get("threshold", 0)) == 40 and int(view.get("index", -1)) == 0, "the founding milestone at 40 residents")
	_check(str(view.get("blocker", "")).contains("Begin"), "no card before the reveal's Begin")
	_check(not c.choose_card(view["token"], _ids(view)[0]), "a choice before Begin is refused")
	_check(not c.can_seal() and not c.seal(c.get_seal_token()), "no Seal with the reveal and the card pending")
	_check(c.region_restart_blocked() and not c.start_new_run(c.get_seal_token(), true), "a fresh Normal run cannot be abandoned before its first Seal")
	_check(_files(dir + "/normal") == 1, "refused commands write nothing")
	# Cold reopen before Begin: the same hand.
	c = P18C.new("normal", dir)
	_check(c.open(), "reopens")
	_eq(_hand(c.get_offer_view()), _hand(view), "the same opening hand after a reopen")
	_check(c.acknowledge_region() and c.card_blocker().is_empty(), "Begin allows the card")
	_check(not c.can_seal(), "the Seal waits for the card")
	_check(not c.seal(c.get_seal_token()), "a Seal with a waiting card is refused")
	var rerolls := int(view["rerolls"])
	_check(rerolls >= 1, "one base reroll")
	_check(c.reroll_offer(view["token"]), "reroll")
	_check(_files(dir + "/normal") == 2, "the reroll is its own generation")
	var rolled := c.get_offer_view()
	_eq(int(rolled["rerolls"]), rerolls - 1, "the reroll is spent")
	_eq(int(rolled["hand"]), 1, "the second hand")
	for id in _ids(rolled):
		_check(not _ids(view).has(id), "the new hand avoids the seen card " + str(id))
	_eq(c.get_card_outcome().get("card_event", {}).get("action", ""), "reroll", "the commit outcome names the reroll")
	_check(c.get_last_outcome().is_empty(), "no report before the first Seal")
	_check(not c.reroll_offer(view["token"]), "a repeated reroll (stale token) is refused")
	_check(not c.choose_card(view["token"], _ids(rolled)[0]), "a choice with the old token is refused")
	_check(not c.choose_card(rolled["token"], "royal_charter") or _ids(rolled).has("royal_charter"), "a card not in the hand is refused")
	_check(_files(dir + "/normal") == 2, "refused commits write nothing")
	# Cold reopen after the reroll: the rerolled hand and the spent reroll.
	c = P18C.new("normal", dir)
	_check(c.open(), "reopens after the reroll")
	_eq(_hand(c.get_offer_view()), _hand(rolled), "the rerolled hand and rerolls persist")
	c.acknowledge_region()
	var pick: String = _ids(rolled)[0]
	var before := c.get_cards_view()
	var homes_before: int = int(before["housing_units"])
	_check(c.choose_card(rolled["token"], pick), "claim " + pick)
	_check(not c.choose_card(rolled["token"], pick), "the same claim again is refused (no double claim)")
	var after := c.get_cards_view()
	_eq((after["history"] as Array).size(), 1, "one card claimed")
	_eq(after["history"][0]["id"], pick, "the claimed card")
	var card := P18Cards.card(pick)
	match str(card["type"]):
		"building", "upgrade":
			_eq(int(after["buildings"][card["kind"]]), int(before["buildings"][card["kind"]]) + 1, "the building stands at once")
		"homes":
			_eq(int(after["housing_units"]), homes_before + P18Cards.HOMES_PER_COTTAGE, "the homes stand at once")
		"technology":
			_check((after["technologies"] as Array).size() == 1, "the technology is known")
	_check(not c.has_pending_offer() and c.can_seal(), "the Seal is allowed once the card is claimed")
	_check(c.start_new_run(c.get_seal_token(), true) == false, "still no abandonment before the first Seal")
	# Seal; then any milestone reached waits for its card.
	var commits := _files(dir + "/normal")
	_check(c.seal(c.get_seal_token()), "seal March 1250")
	_eq(_files(dir + "/normal"), commits + 1, "the Seal is one generation")
	_check(c.get_last_outcome().has("record"), "the report of the Seal")
	_check(c.get_card_outcome().is_empty(), "no card outcome after a Seal")
	var guard := 0
	while not c.has_pending_offer() and guard < 8 and not c.is_terminal():
		guard += 1
		_check(c.seal(c.get_seal_token()), "seal month %d" % (guard + 1))
	if not c.has_pending_offer():
		_check(false, "a milestone was reached within 9 months (route of the default plan)")
		return
	var month_report := JSON.stringify(c.get_last_outcome()["record"], "", true)
	var waiting := c.get_offer_view()
	_check(waiting["blocker"] == "", "no reveal after the first Seal")
	_check(not c.can_seal() and not c.seal(c.get_seal_token()), "the Seal is refused while the milestone card waits")
	var token: Dictionary = waiting["token"]
	_check(c.choose_card(token, _ids(waiting)[0]), "claim the milestone card")
	_eq(JSON.stringify(c.get_last_outcome()["record"], "", true), month_report, "a card commit keeps the sealed report unchanged")
	# Cold reopen after a post-Seal card commit: the report is the Seal's.
	c = P18C.new("normal", dir)
	_check(c.open(), "reopens after a post-Seal card")
	_check(not c.is_region_reveal_pending(), "no reveal after the first Seal")
	_eq(JSON.stringify(c.get_last_outcome().get("record", {}), "", true), month_report, "the last Seal's report is restored on a cold open")
	_check(c.region_restart_blocked() == false, "abandonment is possible after the first Seal")
	_check(_files(dir + "/records") == 0 and _files(dir + "/profile") == 0, "an active run writes no record and no award")


func _test_failed_write() -> void:
	var dir := _fresh("fault")
	var io := FaultIO.new()
	var c := P18C.new("normal", dir, io)
	_check(c.open(), "opens with the fault storage")
	c.acknowledge_region()
	var view := c.get_offer_view()
	var files := _files(dir + "/normal")
	io.fail_write = true
	_check(not c.choose_card(view["token"], _ids(view)[0]), "a failed write does not claim")
	_check(c.get_phase() == RunTx.Phase.SAVE_FAILED, "the save failure is reported")
	_eq(_hand(c.get_offer_view()), _hand(view), "the previous offer is still shown")
	_check((c.get_cards_view()["history"] as Array).is_empty(), "nothing is claimed in memory")
	_eq(_files(dir + "/normal"), files, "nothing new is saved")
	io.fail_write = false
	_check(c.retry_save(), "retry writes the same claim")
	_eq((c.get_cards_view()["history"] as Array).size(), 1, "claimed once after the retry")
	c = P18C.new("normal", dir)
	_check(c.open(), "reopens after the retry")
	_eq((c.get_cards_view()["history"] as Array).size(), 1, "exactly one claim on disk")


## Unsealed plan edits made while a card waits (Inspect town) survive the
## reroll and the claim: re-applied through the guarded plan command to the
## new generation's plan; the stale guard is unchanged and the carried plan
## seals with the new token.
func _test_view_cache() -> void:
	var dir := _fresh("view_cache")
	var c := P18C.new("normal", dir)
	_check(c.open() and c.acknowledge_region(), "cache test opens Normal")
	var initial := c._p18().to_text()
	var before := c.get_view_stats()
	c.set_view_check(true)
	c.begin_view()
	var slot_a: Variant = c._p18()
	var slot_b: Variant = c._p18()
	_check(is_same(slot_a, slot_b), "one copied baseline during refresh")
	var forecast_a: Variant = c._tx.get_forecast()
	var forecast_b: Variant = c._tx.get_forecast()
	_check(is_same(forecast_a, forecast_b), "identical plan reuses forecast during refresh")
	var frozen_text: String = forecast_a.get_text()
	var jobs: Dictionary = c.get_workforce_plan()
	var food: int = int(jobs["jobs"]["food"])
	_check(c.set_assignment("food", food + 1), "edit during refresh")
	var forecast_c: Variant = c._tx.get_forecast()
	_check(not is_same(forecast_a, forecast_c), "changed plan invalidates forecast")
	_check(c.undo(), "undo during refresh")
	var forecast_d: Variant = c._tx.get_forecast()
	_eq(forecast_d.get_text(), frozen_text, "undo recovers exact forecast")
	c.end_view()
	var after := c.get_view_stats()
	_check(int(after["copies"]) == int(before["copies"]) + 1 and int(after["shared"]) > int(before["shared"]), "one copy and shared getters")
	_check(int(after["forecasts"]) >= int(before["forecasts"]) + 3 and int(after["forecasts_shared"]) > int(before["forecasts_shared"]), "forecast reuse and invalidation tracked")
	_eq(after["mutated"], 0, "view state and outcomes were not mutated")
	_eq(c._p18().to_text(), initial, "read-only view and undone edit leave baseline exact")
	_check(not is_same(c._p18(), c._p18()), "outside view baseline copies independent")
	_check(not c.can_restart_challenge() and not c.restart_challenge(c.get_seal_token()), "Normal cannot use practice restart")
	_check(c.get_charter_guide().is_empty(), "Normal has no route guidance")


func _test_plan_carry() -> void:
	var dir := _fresh("carry")
	var c := P18C.new("normal", dir)
	_check(c.open(), "opens for the plan carry")
	c.acknowledge_region()
	var side := Market.choice_id("wood", "side")
	_check(c.apply_edits({side: "export"}), "an unsealed Market edit while the card waits")
	var wf := c.get_workforce_plan()
	if int(wf["unassigned"]) > 0 and int(wf["capacity"]["food"]) > int(wf["jobs"]["food"]):
		_check(c.set_assignment("food", int(wf["jobs"]["food"]) + 1), "an unsealed workforce edit while the card waits")
	var wanted := {}
	for change in c.pending_changes():
		wanted[change["id"]] = change["to"]
	_check(wanted.has(side), "the edit is pending")
	var view := c.get_offer_view()
	var token_before := c.get_seal_token()
	_check(c.reroll_offer(view["token"]), "reroll with unsealed edits")
	_check(c.get_seal_token() != token_before, "the reroll is a new generation")
	_eq(c.get_plan_carry().get("dropped", ["missing"]), [], "nothing dropped by the reroll")
	_eq((c.get_plan_carry().get("kept", []) as Array).size(), wanted.size(), "every edit kept by the reroll")
	for id in wanted:
		_eq(c.get_plan_values().get(id), wanted[id], "kept after the reroll: " + str(id))
	var rolled := c.get_offer_view()
	_check(not c.choose_card(view["token"], _ids(rolled)[0]), "the stale token is still refused")
	_eq(c.get_plan_carry(), {}, "a refused commit carries nothing")
	for id in wanted:
		_eq(c.get_plan_values().get(id), wanted[id], "a refused commit leaves the plan: " + str(id))
	_check(c.choose_card(rolled["token"], _ids(rolled)[0]), "claim with unsealed edits")
	_eq(c.get_plan_carry().get("dropped", ["missing"]), [], "nothing dropped by the claim")
	for id in wanted:
		_eq(c.get_plan_values().get(id), wanted[id], "kept after the claim: " + str(id))
	_check(not c.seal(token_before), "the pre-reroll token cannot seal")
	_check(c.seal(c.get_seal_token()), "the carried plan seals with the current token")
	_eq(c.get_run()["months"], 1, "one month sealed")
	# No edits: nothing to carry.
	var plain := P18C.new("normal", _fresh("carry_plain"))
	_check(plain.open(), "opens without edits")
	plain.acknowledge_region()
	var offer := plain.get_offer_view()
	_check(plain.choose_card(offer["token"], _ids(offer)[0]), "claim without edits")
	_eq(plain.get_plan_carry(), {}, "no carry without edits")
	_check(plain.pending_changes().is_empty(), "the plan is the new town's default")


func _test_charter() -> void:
	var dir := _fresh("guild")
	var c := P18C.new("guild_charter", dir)
	_check(c.open(), "the Guild Charter opens from real prepared Seal")
	_check(c.is_charter() and c.is_practice(), "practice")
	_eq(c.get_directory(), dir + "/guild_charter", "its own slot")
	_eq(int(c.get_run()["serial"]), P18C.CHARTER_SERIAL, "fixed run number")
	_check(not c.is_region_reveal_pending(), "prepared checkpoint is beyond reveal")
	var view := c.get_charter_view()
	_eq([view["open_month"],view["agriculture"],view["forestry"],view["primary"],view["tier"]], [26,3,3,"none",0], "verified checkpoint")
	var first := c.get_offer_view()
	_check(_ids(first).has("granary"), "recognition card present")
	_check(not c.can_seal(), "pending offer blocks Seal")
	_check(not c.apply_guild_suggestion(), "suggested plan cannot bypass pending card")
	var before := _hand(first)
	var reopened := P18C.new("guild_charter",dir)
	_check(reopened.open(), "prepared checkpoint cold open")
	_eq(_hand(reopened.get_offer_view()), before, "same saved hand and token")
	_check(reopened.reroll_offer(first["token"]), "practice reroll")
	_check(not reopened.choose_card(first["token"],"granary"), "stale original token after reroll")
	_check(reopened.start_new_run(reopened.get_seal_token(),true), "restart practice re-prepares canonical checkpoint")
	_eq(_ids(reopened.get_offer_view()), _ids(first), "restart repeats the same opening hand")
	_check(reopened.get_offer_view()["token"] != first["token"], "restart new generation, old tokens refused")
	var route := ["granary","field_boundaries","farm","shelterbelts"]
	var index := 0
	for _step in range(20):
		var hand := reopened.get_offer_view()
		if not hand.is_empty():
			if index>=route.size():break
			_check(_ids(hand).has(route[index]), "exact route card offered")
			if index==0:
				for face in hand["cards"]:
					if face["id"]==route[index]:_check(face["locks_identity"], "locking card warns")
			if not reopened.choose_card(hand["token"],route[index]):
				_check(false,"claim verified route card")
				break
			index+=1
			if index==route.size():break
		_check(reopened.apply_guild_suggestion(),"practice suggested plan edits applied")
		_check(reopened.seal(reopened.get_seal_token()),"practice seals actual month")
	var final := reopened.get_charter_view()
	_eq([final["status"],final["primary"],final["tier"],final["hybrid"],final["open_month"]],["complete","agriculture",2,true,35],"recognition/tier/hybrid in real route")
	_check(not reopened.can_seal(), "completed challenge stops Seal")
	for sub in ["normal","records","profile","charter_records","charter_profile"]:
		_eq(_files(dir+"/"+sub),0,"practice writes no normal records/profile")


func _test_charter_failed_preparation() -> void:
	var dir := _fresh("guild_fault")
	var io := FaultIO.new()
	# Permit the opening generation, then fail the preparation's first write.
	io.before_write = func() -> void:
		if io.write_calls >= 1:
			io.fail_write = true
	var c := P18C.new("guild_charter", dir, io)
	_check(not c.open(), "prepared Guild write can fail after opening saved")
	_check(c.get_phase() == RunTx.Phase.SAVE_FAILED, "Guild prepare failure is a save failure")
	_eq(c.get_charter_view().get("open_month"), 1, "failed prepare leaves genuine opening")
	_eq(_files(dir + "/guild_charter"), 1, "only opening generation exists")
	var opening := c.get_offer_view()
	if opening.is_empty():
		_check(false, "unprepared opening has a saved offer")
		return
	_check(not c.discard_failed_save(), "discard cannot expose unprepared opening while storage still fails")
	_check(c.get_phase() == RunTx.Phase.SAVE_FAILED, "failed reprepare remains recoverable")
	_check(not c.choose_card(opening["token"], _ids(opening)[0]), "cannot choose from unprepared opening")
	_check(not c.reroll_offer(opening["token"]), "cannot reroll unprepared opening")
	_check(not c.can_seal() and not c.seal(c.get_seal_token()), "cannot seal unprepared opening")
	_eq(_files(dir + "/guild_charter"), 1, "failed discard and rejected actions write no generation")
	io.before_write = Callable()
	io.fail_write = false
	_check(c.discard_failed_save(), "discard re-prepares after storage recovers")
	var recovered := c.get_charter_view()
	_eq([recovered.get("open_month"), recovered.get("peak"), recovered.get("agriculture"), recovered.get("forestry"), recovered.get("primary")], [26,124,3,3,"none"], "genuine prepared checkpoint recovered")
	var first := c.get_offer_view()
	_check(_ids(first).has("granary"), "prepared offer contains recognition card")
	_check(not c.choose_card(opening["token"], _ids(opening)[0]), "unprepared opening token is stale")
	var reopen := P18C.new("guild_charter", dir)
	_check(reopen.open(), "recovered prepared checkpoint cold opens")
	_eq(_hand(reopen.get_offer_view()), _hand(first), "recovered exact offer after cold open")
	_check(reopen.choose_card(first["token"], "granary"), "recovered checkpoint remains playable")
	for sub in ["normal","records","profile","charter_records","charter_profile"]:
		_eq(_files(dir + "/" + sub), 0, "recovery writes no score or profile records")


func _test_profile() -> void:
	var dir := _fresh("profile")
	var profile := P18Profile.new(dir + "/profile", "normal")
	_check(profile.reload(), "a fresh P18 profile")
	_eq(profile.ranks(), Prog.empty_profile_ranks(), "seven ranks at 0")
	_eq(profile.claim({"id": "normal_run_000001", "serial": 1, "score": 2050}), P11Profile.Result.ADDED, "an award")
	_eq(profile.claim({"id": "normal_run_000001", "serial": 1, "score": 2050}), P11Profile.Result.ALREADY, "the same award once")
	_eq(profile.balance(), 20, "floor(2050 / 100) LP")
	_eq(profile.purchase("pace", profile.generation()), P11Profile.Result.ADDED, "Swift counsel rank 1")
	_eq(profile.purchase("food", profile.generation()), P11Profile.Result.ADDED, "a P11 talent in the P18 profile")
	var stale := profile.generation() - 1
	_eq(profile.purchase("rerolls", stale), P11Profile.Result.REFUSED, "a stale purchase is refused")
	_eq(profile.balance(), 10, "5 + 5 LP spent")
	_eq(profile.ranks()["pace"], 1, "the rank")
	_eq(profile.split_ranks()[1], {"fortune": 0, "pace": 1, "rerolls": 0}, "the Progression snapshot of the next run")
	_eq(profile.reset(profile.generation()), P11Profile.Result.REFUSED, "the P18 profile is never reset")
	var p11 := P11Profile.new(dir + "/profile", "normal")
	_check(not p11.reload(), "the P11 reader refuses the P18 profile (no migration)")
	# This hand-made award has no run record: the controller's books refuse it
	# (P11 rule) before any slot is created.
	var c := P18C.new("normal", dir)
	_check(not c.open(), "an award without its P18 run record is refused")
	_eq(_files(dir + "/normal"), 0, "no run is created over inconsistent books")
	_eq(_files(dir + "/records"), 0, "no record is invented")
	# The ranks the next run starts with: a profile whose awards are backed
	# by records is exercised by the UI suite; here the split itself.
	var split := Prog.split_profile_ranks(profile.ranks())
	_eq(int(split[0]["food"]), 1, "the P11 rank goes to the slot's legacy talents")
	_eq(int(split[1]["pace"]), 1, "the Progression rank goes to the card snapshot")

## Reproduce the owner's accumulated 52-generation Guild Charter slot using
## the pre-compaction store. All files are authentic opening/Seal snapshots.
func _test_practice_archive() -> void:
	var dir := _fresh("guild_archive")
	var path := dir + "/guild_charter"
	var archive := path + "/verified_history"
	var old_store := preload("res://persistence/generation_store.gd").new(path, null, preload("res://app/p18_store_codec.gd").new("normal"))
	var slot_script := preload("res://domain/p18_state.gd")
	var fixture := preload("res://app/p18_guild_fixture.gd")
	var legacy := preload("res://domain/p11_legacy.gd")
	var io := preload("res://persistence/storage_io.gd").new()
	var next_gen := 0
	var last: Variant = null
	var last_report: Dictionary = {}
	for attempt in 26:
		var opening: Variant = slot_script.open_p18(next_gen, P18C.CHARTER_SERIAL, legacy.empty_ranks(), Prog.empty_ranks())
		var written := old_store.write_generation(opening, {})
		_check(written.status == preload("res://persistence/write_result.gd").Status.COMMITTED, "legacy opening %d saved" % attempt)
		var prepared := fixture.prepare_fast(opening)
		_check(not prepared.is_empty(), "authentic prepared fixture %d" % attempt)
		if prepared.is_empty():
			return
		last = prepared["state"]
		last_report = prepared["outcome"]
		written = old_store.write_generation(last, last_report)
		_check(written.status == preload("res://persistence/write_result.gd").Status.COMMITTED, "legacy checkpoint %d saved" % attempt)
		next_gen = last.generation + 1
	var before_names := DirAccess.get_files_at(path)
	_eq(before_names.size(),52,"52 historical generations")
	var hashes: Dictionary = {}
	for name in before_names:
		hashes[name] = FileAccess.get_sha256(path + "/" + name)
	# If archival maintenance cannot rename, recovery still succeeds and
	# preserves every file. An interrupted individual move is safe, too.
	var fault := FaultIO.new()
	fault.die_after_rename = true
	var interrupted := P18C.new("guild_charter", dir, fault)
	_check(interrupted.open(), "interrupted archive move leaves valid recovered state")
	_eq(interrupted.get_seal_token(), last.generation, "interrupted maintenance preserves token")
	var t := Time.get_ticks_usec()
	var migrated := P18C.new("guild_charter", dir)
	_check(migrated.open(), "old slot migrates without reroll")
	var slow_ms := (Time.get_ticks_usec() - t) / 1000.0
	_eq(migrated.get_seal_token(),last.generation,"newest generation is unchanged")
	_eq(migrated._p18().to_text(),last.to_text(),"exact baseline unchanged")
	_eq(migrated.get_last_outcome(),last_report,"exact last Seal report unchanged")
	_eq(_files(path), 4, "four active recovery snapshots retained")
	_eq(_files(archive), 48, "all older snapshots archived")
	for name in before_names:
		var active_file := path + "/" + name
		var archived_file := archive + "/" + name
		_check(io.file_exists(active_file) != io.file_exists(archived_file),"one location for " + name)
		var file := active_file if io.file_exists(active_file) else archived_file
		_eq(FileAccess.get_sha256(file),hashes[name],"original bytes retained " + name)
	t = Time.get_ticks_usec()
	var fast := P18C.new("guild_charter",dir)
	_check(fast.open(),"post-compaction reopen")
	var fast_ms := (Time.get_ticks_usec() - t) / 1000.0
	print("Guild archive benchmark: 52 files migration %.0f ms; %d files reopen %.0f ms" % [slow_ms,_files(path),fast_ms])
	_eq(fast._p18().to_text(),last.to_text(),"fast reopen exact baseline")
	_eq(fast.get_last_outcome(),last_report,"fast reopen exact report")
	_eq(_hand(fast.get_offer_view()),_hand(migrated.get_offer_view()),"exact same offer after compaction")
	# New practice restarts keep active recovery bounded rather than allowing
	# every earlier attempt to slow the next opening.
	for attempt in 3:
		_check(fast.restart_challenge(fast.get_seal_token()),"practice restart after migration")
		_eq(_files(path),4,"active count stays bounded after restart")
	var offer := fast.get_offer_view()
	var report := fast.get_last_outcome()
	_check(fast.choose_card(offer["token"],"granary"),"claim after compaction")
	var after := P18C.new("guild_charter",dir)
	_check(after.open(),"cold reopen of card generation after compaction")
	_eq(after.get_last_outcome(),report,"last genuine Seal retained across card and reopen")
	_eq(after.get_seal_token(),fast.get_seal_token(),"no rollback on card resume")
	_check(not after.choose_card(offer["token"],"granary"),"old token rejected")
	# Complete current attempt, retaining all original player history in snapshots.
	var route := ["field_boundaries","farm","shelterbelts"]
	var index := 0
	for step in 20:
		var hand := after.get_offer_view()
		if not hand.is_empty():
			if index >= route.size():
				break
			if not after.choose_card(hand["token"], route[index]):
				_check(false,"remaining verified route after compaction")
				break
			index += 1
			if index == route.size():
				break
		_check(after.apply_guild_suggestion() and after.seal(after.get_seal_token()),"seal after compaction")
	_eq(after.get_charter_view()["status"],"complete","practice still completes")
	# Fallback: only under disposable test root, corrupt every current
	# checkpoint. The archive is strictly recovered, not discarded or trusted.
	var archive_store := preload("res://persistence/generation_store.gd").new(archive,null,preload("res://app/p18_store_codec.gd").new("normal"))
	var archived := archive_store.recover()
	_check(archived.status == preload("res://persistence/recovery_result.gd").Status.LOADED,"archived history strictly recoverable")
	var prior_gen: int = archived.envelope.get_state().generation
	for name in DirAccess.get_files_at(path):
		var file := FileAccess.open(path + "/" + name, FileAccess.WRITE)
		file.store_string("corrupt test checkpoint")
		file.close()
	var recovery := preload("res://app/p18_practice_store.gd").new(path,null,preload("res://app/p18_store_codec.gd").new("normal")).recover()
	_check(recovery.status == preload("res://persistence/recovery_result.gd").Status.LOADED,"all corrupt active snapshots fall back to strict archival recovery")
	_eq(recovery.envelope.get_state().generation, prior_gen,"newest valid archive generation restored")
	for sub in ["normal","records","profile","charter_records","charter_profile"]:
		_eq(_files(dir + "/" + sub),0,"archive never touches " + sub)
