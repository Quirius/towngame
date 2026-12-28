extends SceneTree
## P17 Stage B controller, transaction, records and profile, headless: the
## P17 Normal opening (region and opening hand saved before anything is
## shown), the reveal before any card, no abandonment before the first Seal,
## the atomic reroll and choice commits (tokens, stale and repeated requests,
## a failed write keeping the previous state, retry), the Seal refused while a
## card waits, cold reopens restoring the same hand, rerolls and the last
## Seal's report, the town effect of a claimed card, the Charter Year (fixed
## run number, same hands after a restart, no record, no award, its own
## directories) and the P17 profile (seven talents, P17-only ledger, the P11
## reader refusing it). Writes only under user://p17_stage_b_tests.
const P17C := preload("res://app/p17_month_controller.gd")
const P17Profile := preload("res://app/p17_profile.gd")
const P11Profile := preload("res://app/p11_profile.gd")
const P17Book := preload("res://app/p17_record_book.gd")
const P17Cards := preload("res://domain/p17_cards.gd")
const Prog := preload("res://domain/p17_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")
const FaultIO := preload("res://tests/fault_storage_io.gd")
const RunTx := preload("res://app/run_transaction.gd")
const Market := preload("res://domain/p13_market.gd")

const TEST_ROOT := "user://p17_stage_b_tests"

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	_test_refused_roots()
	_test_normal()
	_test_failed_write()
	_test_plan_carry()
	_test_charter()
	_test_profile()
	_remove_tree(TEST_ROOT)
	print("test_p17_controller: %d checks, %d failures" % [_checks, _failures])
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
	for earlier in ["user://towngame/p16", "user://towngame/p15", "user://towngame/p10", "user://towngame/active_run"]:
		var c := P17C.new("normal", earlier)
		_check(not c.open(), "a P17 controller refuses the earlier root " + earlier)
	var bad := P17C.new("geography", _fresh("keys"))
	_check(not bad.open(), "an unknown P17 key is refused")
	_check(_files(TEST_ROOT + "/keys/geography") == 0, "nothing written for a refused key")


func _test_normal() -> void:
	var dir := _fresh("normal")
	var c := P17C.new("normal", dir)
	_check(c.open(), "P17 Normal opens")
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
	c = P17C.new("normal", dir)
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
	c = P17C.new("normal", dir)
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
	var card := P17Cards.card(pick)
	match str(card["type"]):
		"building", "upgrade":
			_eq(int(after["buildings"][card["kind"]]), int(before["buildings"][card["kind"]]) + 1, "the building stands at once")
		"homes":
			_eq(int(after["housing_units"]), homes_before + P17Cards.HOMES_PER_COTTAGE, "the homes stand at once")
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
	c = P17C.new("normal", dir)
	_check(c.open(), "reopens after a post-Seal card")
	_check(not c.is_region_reveal_pending(), "no reveal after the first Seal")
	_eq(JSON.stringify(c.get_last_outcome().get("record", {}), "", true), month_report, "the last Seal's report is restored on a cold open")
	_check(c.region_restart_blocked() == false, "abandonment is possible after the first Seal")
	_check(_files(dir + "/records") == 0 and _files(dir + "/profile") == 0, "an active run writes no record and no award")


func _test_failed_write() -> void:
	var dir := _fresh("fault")
	var io := FaultIO.new()
	var c := P17C.new("normal", dir, io)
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
	c = P17C.new("normal", dir)
	_check(c.open(), "reopens after the retry")
	_eq((c.get_cards_view()["history"] as Array).size(), 1, "exactly one claim on disk")


## Unsealed plan edits made while a card waits (Inspect town) survive the
## reroll and the claim: re-applied through the guarded plan command to the
## new generation's plan; the stale guard is unchanged and the carried plan
## seals with the new token.
func _test_plan_carry() -> void:
	var dir := _fresh("carry")
	var c := P17C.new("normal", dir)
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
	var plain := P17C.new("normal", _fresh("carry_plain"))
	_check(plain.open(), "opens without edits")
	plain.acknowledge_region()
	var offer := plain.get_offer_view()
	_check(plain.choose_card(offer["token"], _ids(offer)[0]), "claim without edits")
	_eq(plain.get_plan_carry(), {}, "no carry without edits")
	_check(plain.pending_changes().is_empty(), "the plan is the new town's default")


func _test_charter() -> void:
	var dir := _fresh("charter")
	var c := P17C.new("charter", dir)
	_check(c.open(), "the Charter Year opens")
	_check(c.is_charter() and c.is_practice(), "practice")
	_eq(c.get_directory(), dir + "/charter", "its own slot")
	_eq(int(c.get_run()["serial"]), P17C.CHARTER_SERIAL, "the fixed run number")
	_eq(c.get_region_view()["archetype"], Geo.region_for_run(P17C.CHARTER_SERIAL)["archetype"], "the fixed region")
	_eq(c.get_progression(), Prog.empty_ranks(), "no Progression ranks")
	var first := c.get_offer_view()
	var view := c.get_charter_view()
	_eq([view["status"], view["claimed"], view["months"]], ["active", 0, 0], "the goal starts")
	_check(not c.region_restart_blocked(), "practice can restart before the first Seal")
	c.acknowledge_region()
	_check(c.reroll_offer(first["token"]), "a reroll in the Charter Year")
	_check(c.restart_challenge(c.get_seal_token()), "restart")
	_eq(int(c.get_run()["serial"]), P17C.CHARTER_SERIAL, "the same run number after a restart")
	_eq(_ids(c.get_offer_view()), _ids(first), "the same opening hand after a restart (a restart redraws nothing)")
	_eq(int(c.get_offer_view()["rerolls"]), int(first["rerolls"]), "the reroll is back, the hands are the same")
	_check(c.get_award().is_empty() and c.get_award_preview() == -1, "the challenge has no award")
	_check(c.purchase_blocker("pace").contains("Normal"), "no purchase in the challenge")
	for sub in ["normal", "records", "profile", "charter_records", "charter_profile"]:
		_eq(_files(dir + "/" + sub), 0, "the Charter Year writes nothing in " + sub)


func _test_profile() -> void:
	var dir := _fresh("profile")
	var profile := P17Profile.new(dir + "/profile", "normal")
	_check(profile.reload(), "a fresh P17 profile")
	_eq(profile.ranks(), Prog.empty_profile_ranks(), "seven ranks at 0")
	_eq(profile.claim({"id": "normal_run_000001", "serial": 1, "score": 2050}), P11Profile.Result.ADDED, "an award")
	_eq(profile.claim({"id": "normal_run_000001", "serial": 1, "score": 2050}), P11Profile.Result.ALREADY, "the same award once")
	_eq(profile.balance(), 20, "floor(2050 / 100) LP")
	_eq(profile.purchase("pace", profile.generation()), P11Profile.Result.ADDED, "Swift counsel rank 1")
	_eq(profile.purchase("food", profile.generation()), P11Profile.Result.ADDED, "a P11 talent in the P17 profile")
	var stale := profile.generation() - 1
	_eq(profile.purchase("rerolls", stale), P11Profile.Result.REFUSED, "a stale purchase is refused")
	_eq(profile.balance(), 10, "5 + 5 LP spent")
	_eq(profile.ranks()["pace"], 1, "the rank")
	_eq(profile.split_ranks()[1], {"fortune": 0, "pace": 1, "rerolls": 0}, "the Progression snapshot of the next run")
	_eq(profile.reset(profile.generation()), P11Profile.Result.REFUSED, "the P17 profile is never reset")
	var p11 := P11Profile.new(dir + "/profile", "normal")
	_check(not p11.reload(), "the P11 reader refuses the P17 profile (no migration)")
	# This hand-made award has no run record: the controller's books refuse it
	# (P11 rule) before any slot is created.
	var c := P17C.new("normal", dir)
	_check(not c.open(), "an award without its P17 run record is refused")
	_eq(_files(dir + "/normal"), 0, "no run is created over inconsistent books")
	_eq(_files(dir + "/records"), 0, "no record is invented")
	# The ranks the next run starts with: a profile whose awards are backed
	# by records is exercised by the UI suite; here the split itself.
	var split := Prog.split_profile_ranks(profile.ranks())
	_eq(int(split[0]["food"]), 1, "the P11 rank goes to the slot's legacy talents")
	_eq(int(split[1]["pace"]), 1, "the Progression rank goes to the card snapshot")
