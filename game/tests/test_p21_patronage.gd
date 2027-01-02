extends SceneTree
## Holy Patronage (app/p21_patronage_fixture.gd, p21_patronage_transaction.gd,
## p21_patronage_controller.gd). No check here is conditional: a missing
## route, an unreached Open Control or an unpinned checkpoint is a failure.
##   the route: SERIAL and POLICY chosen; the card-level route meets the
##     Church from 80 and Open Control from 120 residents; the whole guided
##     route completes through the real resolver;
##   the warm-up: deterministic at several generation offsets, a valid slot
##     the ordinary codec accepts; the packaged checkpoint byte-pinned, equal
##     to the slow preparation, tampering and other runs refused, a missing
##     asset falls back;
##   Open Control through the real resolver, every generation round-tripped
##     through the P21 codec and play continued from the decoded slot: the
##     claim (controlled, credibility -20, transition 2), the two transition
##     Seals, never offered again, never reverting, a duplicate claim and
##     forged independence refused; the subsidy leaves the Lord's closing;
##   the practice controller: the P21 Normal controller still refuses the key,
##     the practice refuses other roots and keys, prepares at once, plays the
##     guided route to completion, stops the Seal after it, earns nothing
##     real, restarts with the same hand, archives older attempts, recovers a
##     failed preparation write, keeps its active files bounded and reopens
##     cold; nothing under user://towngame/p20 or user://towngame/p21 changes.
## Writes only under user://p21_stage_b_tests.
const F := preload("res://app/p21_patronage_fixture.gd")
const PC := preload("res://app/p21_patronage_controller.gd")
const C := preload("res://app/p21_month_controller.gd")
const S := preload("res://domain/p21_state.gd")
const M := preload("res://domain/p21_month.gd")
const K := preload("res://domain/p21_cards.gd")
const Church := preload("res://domain/p21_church.gd")
const P18 := preload("res://domain/p18_cards.gd")
const D := preload("res://domain/p20_difficulty.gd")
const Codec := preload("res://persistence/p21_generation_codec.gd")
const Practice := preload("res://app/p18_practice_store.gd")
const FaultIO := preload("res://tests/fault_storage_io.gd")
const RunTx := preload("res://app/run_transaction.gd")

const TEST_ROOT := "user://p21_stage_b_tests"
const REAL_ROOTS := ["user://towngame/p20", "user://towngame/p21"]
const EXTRA_SEALS := 3

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_remove_tree(TEST_ROOT)
	var before := {}
	for r in REAL_ROOTS:
		before[r] = _tree_hashes(r)
	_check(F.has_route(), "the Holy Patronage route is chosen (set SERIAL and POLICY from tests/run_p21_patronage_search.gd)")
	if F.has_route():
		_test_route()
		_test_warmup()
		_test_checkpoint()
		_test_control()
		_test_controller()
	for r in REAL_ROOTS:
		_eq(_tree_hashes(r), before[r], "no file under %s changed" % r)
	_remove_tree(TEST_ROOT)
	print("test_p21_patronage: %d checks, %d failures" % [_checks, _failures])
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


func _tree_hashes(path: String) -> Dictionary:
	var out := {}
	if not DirAccess.dir_exists_absolute(path):
		return out
	for sub in DirAccess.get_directories_at(path):
		out.merge(_tree_hashes(path + "/" + sub))
	for file in DirAccess.get_files_at(path):
		out[path + "/" + file] = FileAccess.get_sha256(path + "/" + file)
	return out


func _files(path: String) -> int:
	return DirAccess.get_files_at(path).size() if DirAccess.dir_exists_absolute(path) else 0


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


# --- The route ----------------------------------------------------------------------------

func _test_route() -> void:
	var route := F.card_route()
	var marks := F.marks(route)
	_check(int(marks["church"]) >= 0 and int(marks["control"]) > int(marks["church"]), "the seeded hands found the Church, then offer Open Control")
	if int(marks["control"]) < 0:
		return
	_check(int(route[int(marks["church"])]["threshold"]) >= K.CHURCH_GATE, "the Church is offered from %d residents" % K.CHURCH_GATE)
	_check(int(route[int(marks["control"])]["threshold"]) >= int(P18.TIER_GATES["exceptional"]), "Open Control only at the Exceptional gate")
	for step in route:
		_check((step["hand"] as Array).has(step["card"]), "the route's card is in its hand at milestone %d" % int(step["index"]))
	_eq(F.card_route(), route, "the card-level route is deterministic")
	var t := Time.get_ticks_msec()
	var result := F.simulate_route(F.SERIAL, F.POLICY)
	print("test_p21_patronage: route run=%d policy=%d ok=%s reason=%s checkpoint_month=%d founded=%d subsidy=%d charity=%d controlled=%d complete=%d seals=%d ms=%d" % [
		F.SERIAL, F.POLICY, str(result["ok"]), result["reason"], result["checkpoint_month"], result["founded_month"], result["first_subsidy_month"],
		result["first_charity_month"], result["controlled_month"], result["complete_month"], result["guided_seals"], Time.get_ticks_msec() - t])
	_check(bool(result["ok"]), "the guided route completes through the real resolver: %s" % result["reason"])


# --- The warm-up ---------------------------------------------------------------------------

func _test_warmup() -> void:
	var codec := Codec.new("normal")
	for offset in [0, 100]:
		var initial: Variant = F.opening(offset)
		var opening_text: String = initial.to_text()
		var prepared := F.prepare(initial)
		_check(not prepared.is_empty(), "the warm-up prepares at offset %d" % offset)
		if prepared.is_empty():
			continue
		_check(initial.to_text() == opening_text, "the preparation does not mutate the opening")
		var state: Variant = prepared["state"]
		_check(state.started == offset and state.validate().is_empty() and not state.church_founded() and not M.offer_view(state).is_empty(),
			"a valid, unfounded slot with a pending milestone at offset %d" % offset)
		_eq([state.applied_level(), state.difficulty_pending(), state.ambition_pending()], ["normal", false, false], "Normal, no founding decision pending")
		var errors: Array[String] = []
		var text := codec.encode(state, prepared["outcome"], errors)
		_check(not text.is_empty() and errors.is_empty(), "the ordinary P21 codec accepts the prepared Seal")
		var env: Variant = codec.decode(text)
		_check(env.is_valid() and env.get_state().to_text() == state.to_text(), "the exact prepared slot decodes")
		_eq(F.prepare(F.opening(offset))["state"].to_text(), state.to_text(), "the warm-up is deterministic")
	_check(F.prepare(F.opening(0, F.SERIAL + 1)).is_empty(), "another run is refused")
	var other: Variant = F.opening(0)
	var step: Variant = M.choose(other, M.offer_token(other), _ids(M.offer_view(other))[0])
	_check(step.is_ok() and F.prepare(step.get_state()).is_empty(), "only a fresh opening is prepared")


func _test_checkpoint() -> void:
	_check(F.CHECKPOINT_BYTES > 0 and not F.CHECKPOINT_SHA256.is_empty(), "the checkpoint is generated and pinned (tests/generate_p21_patronage_checkpoint.gd)")
	if F.CHECKPOINT_BYTES <= 0:
		return
	var asset := FileAccess.get_file_as_string(F.CHECKPOINT_PATH)
	_check(asset.to_utf8_buffer().size() == F.CHECKPOINT_BYTES and asset.sha256_text() == F.CHECKPOINT_SHA256, "the packaged checkpoint byte pin")
	var codec := Codec.new("normal")
	for offset in [0, 100, 1000000]:
		var initial: Variant = F.opening(offset)
		var slow := F.prepare(initial)
		var t := Time.get_ticks_msec()
		var fast := F.prepare_fast(initial)
		var fast_ms := Time.get_ticks_msec() - t
		_check(not slow.is_empty() and not fast.is_empty() and bool(fast.get("checkpoint_used", false)), "the fast path is used at offset %d" % offset)
		if slow.is_empty() or fast.is_empty():
			continue
		print("test_p21_patronage: checkpoint offset=%d fast_ms=%d" % [offset, fast_ms])
		_check(fast["state"].to_text() == slow["state"].to_text(), "the same canonical slot at offset %d" % offset)
		_eq(fast["outcome"], slow["outcome"], "the same exact outcome at offset %d" % offset)
		if offset == 0:
			var errors: Array[String] = []
			_check(codec.encode(fast["state"], fast["outcome"], errors) == asset, "the slow preparation reproduces the checked-in bytes")
	var zero: Variant = F.opening(0)
	_check(F.prepare_from_checkpoint(zero, "{}").is_empty(), "a shortened resource is refused")
	var tampered := asset.substr(0, asset.length() - 1) + ("!" if not asset.ends_with("!") else "?")
	_check(F.prepare_from_checkpoint(zero, tampered).is_empty(), "a same-sized tampered resource is refused")
	var fallback := F.prepare_fast(zero, "res://fixtures/absent_p21_checkpoint.json")
	_check(not fallback.is_empty() and not fallback.has("checkpoint_used"), "a missing asset falls back to the real preparation")
	_check(F.prepare_from_checkpoint(F.opening(0, F.SERIAL + 1), asset).is_empty(), "another run refuses the asset")


# --- Open Control through the real resolver -------------------------------------------------

## One generation through the codec: encoded from step, decoded, and the
## decoded slot returned (null on failure).
func _through_codec(codec: Variant, step: Variant, label: String) -> Variant:
	if not step.is_ok():
		_check(false, "%s: %s" % [label, step.get_errors()])
		return null
	var errors: Array[String] = []
	var text: String = codec.encode(step.get_state(), step.get_outcome(), errors)
	if text.is_empty():
		_check(false, "%s encodes: %s" % [label, errors])
		return null
	var env: Variant = codec.decode(text)
	if not env.is_valid() or env.get_state().to_text() != step.get_state().to_text():
		_check(false, "%s decodes to the same slot" % label)
		return null
	return env.get_state()


func _test_control() -> void:
	var prepared := F.prepare(F.opening(0))
	if prepared.is_empty():
		_check(false, "the warm-up for the Open Control run")
		return
	var codec := Codec.new("normal")
	var route := F.card_route()
	var marks := F.marks(route)
	var state: Variant = prepared["state"]
	var subsidy_set := false
	var controlled_at := 0
	var credibility_before := 0
	var transition_seals := 0
	var after_ok := true
	var treasury_ok := true
	var seals := 0
	var extra := -1
	var duplicate_tested := false
	for s in F.GUIDED_SEALS_MAX + EXTRA_SEALS:
		var guard := 0
		while not M.offer_view(state).is_empty() and guard < F.ROUTE_INDEX_MAX:
			guard += 1
			var view := M.offer_view(state)
			var index := int(view["index"])
			var card := str(route[index]["card"]) if index < route.size() else F.pick(_ids(view))
			if controlled_at > 0:
				after_ok = after_ok and not _ids(view).has("open_control")
				if not duplicate_tested:
					duplicate_tested = true
					_check(not M.choose(state, view["token"], "open_control").is_ok(), "a second Open Control claim is refused")
			if card == "open_control":
				credibility_before = int(state.church["credibility"])
			var next: Variant = _through_codec(codec, M.choose(state, view["token"], card), "claim %s" % card)
			if next == null:
				return
			state = next
			if card == "open_control":
				controlled_at = state.town.month
				_eq([state.church["status"], state.church["controlled"], state.church["transition"], state.church["credibility"]],
					["controlled", controlled_at, Church.TRANSITION_MONTHS, maxi(0, credibility_before - Church.CONTROL_CREDIBILITY_LOSS)],
					"Open Control through the real resolver: controlled, credibility -20, the transition ahead")
				_check(int(view["index"]) == int(marks["control"]), "claimed at the route's milestone")
				_check(not K.blocker("open_control", state.cards["ledger"], 999, state.church_claims()).is_empty(), "never eligible again")
				var refusal: Array[String] = []
				_check(Church.after_card(state.church, "open_control", state.town.month, refusal).is_empty() and not refusal.is_empty(),
					"the Church rules refuse a second control")
		if state.church_founded() and not subsidy_set and M.subsidy_blocker(state, F.SUGGESTED_SUBSIDY).is_empty():
			var changed: Variant = _through_codec(codec, M.set_subsidy(state, M.subsidy_event(M.church_token(state), F.SUGGESTED_SUBSIDY)), "subsidy")
			if changed == null:
				return
			state = changed
			subsidy_set = true
		var plan: Variant = F.suggested_plan(state)
		var step: Variant = M.resolve(state, plan.freeze())
		if not step.is_ok():
			_check(false, "Seal %d: %s" % [seals + 1, step.get_errors()])
			return
		var report: Dictionary = step.get_outcome()["church"]
		var record: Dictionary = step.get_outcome()["record"]
		var next_state: Variant = _through_codec(codec, step, "Seal %d" % (seals + 1))
		if next_state == null:
			return
		var was_controlled: bool = state.church_controlled()
		state = next_state
		seals += 1
		if not report.is_empty():
			treasury_ok = treasury_ok and int(state.town.stocks["coin"]) == int(record["treasury"]["closing"]) - int(report["subsidy"])
		if was_controlled:
			after_ok = after_ok and state.church_controlled() and str(report["status"]) == "controlled"
			if transition_seals < Church.TRANSITION_MONTHS:
				transition_seals += 1
				_eq(int(state.church["transition"]), Church.TRANSITION_MONTHS - transition_seals, "the transition counts down at Seal %d after control" % transition_seals)
				_check(int(report["transition_legitimacy"]) <= Church.TRANSITION_LEGITIMACY, "the transition costs at most 2 Legitimacy")
			else:
				_eq(int(report["transition_legitimacy"]), 0, "no transition cost after the two Seals")
		if state.is_finished():
			break
		if extra < 0 and bool(F.objectives_of(state)["complete"]):
			extra = 0
		elif extra >= 0:
			extra += 1
			if extra >= EXTRA_SEALS:
				break
	print("test_p21_patronage: control run=%d controlled_at=%d transition_seals=%d seals=%d extra=%d status=%s credibility=%d" % [F.SERIAL, controlled_at,
		transition_seals, seals, extra, state.church["status"], state.church["credibility"]])
	_check(controlled_at > 0, "Open Control is claimed through the real resolver")
	_eq(transition_seals, Church.TRANSITION_MONTHS, "both transition Seals are sealed")
	_check(after_ok and state.church_controlled(), "the controlled Church never reverts and Open Control is never offered again")
	_check(extra >= 0, "the practice objectives are all met")
	_check(treasury_ok, "the Lord's Coin is the month's closing less the subsidy paid")
	_check(duplicate_tested or state.is_finished() or extra >= 0, "a later milestone was offered after control")
	_test_forgery(state, codec)


## A controlled slot forged back to independence, or without its Open
## Control entry, is refused by the slot check and by the codec.
func _test_forgery(state: Variant, codec: Variant) -> void:
	var errors: Array[String] = []
	var d: Dictionary = state.to_dict_checked(errors)
	var forged: Dictionary = d.duplicate(true)
	forged["church"]["status"] = "independent"
	forged["church"]["controlled"] = "0"
	forged["church"]["transition"] = "0"
	var problems: Array[String] = []
	_check(S.decode_p21(forged, problems) == null or not S.decode_p21(forged, problems).validate().is_empty(), "a Church forged back to independence is refused")
	var history: Array = d["cards"]["history"]
	var without: Dictionary = d.duplicate(true)
	var kept := []
	for e in history:
		if str(e["chosen"]) != "open_control":
			kept.append(e)
	without["cards"]["history"] = kept
	problems.clear()
	_check(S.decode_p21(without, problems) == null or not S.decode_p21(without, problems).validate().is_empty(), "a history without its Open Control entry is refused")


# --- The practice controller ---------------------------------------------------------------------

func _test_controller() -> void:
	var dir := _fresh("controller")
	var normal := C.new("holy_patronage", dir)
	_check(not normal.open(), "the P21 Normal controller still refuses the practice key")
	for earlier in ["user://towngame/p20", "user://towngame/p19", "user://towngame/p18"]:
		_check(not PC.new("holy_patronage", earlier).open(), "the practice refuses the earlier root " + earlier)
	_check(not PC.new("normal", dir).open(), "the practice class opens only its own key")
	_eq(_files(dir + "/normal"), 0, "nothing written by the refusals")
	var t := Time.get_ticks_msec()
	var c := PC.new("holy_patronage", dir)
	_check(c.open(), "Holy Patronage opens and prepares: %s" % [c.get_errors()])
	var open_ms := Time.get_ticks_msec() - t
	print("test_p21_patronage: first open ms=%d %s" % [open_ms, JSON.stringify(c.get_patronage_stats())])
	var view := c.get_patronage_view()
	_eq([view.get("status"), int(c.get_run()["serial"]), c.is_practice()], ["active", F.SERIAL, true], "the prepared practice run")
	_eq([c.get_difficulty_view()["pending"], c.get_ambition_view()["locked"], c.is_region_reveal_pending()], [false, true, false],
		"no difficulty, Ambition or region screen: the run is already under way")
	_check(c.has_pending_offer() and not c.has_church(), "the route's milestones wait; no Church yet")
	var first_hand := _ids(c.get_offer_view())
	var reopen := PC.new("holy_patronage", dir)
	t = Time.get_ticks_msec()
	_check(reopen.open(), "a cold reopen")
	print("test_p21_patronage: cold reopen ms=%d" % (Time.get_ticks_msec() - t))
	_eq(_ids(reopen.get_offer_view()), first_hand, "the same hand after a cold reopen")
	c = reopen
	# The guided route through the controller.
	var seals := 0
	while str(c.get_patronage_view()["status"]) == "active" and seals < F.GUIDED_SEALS_MAX:
		var guard := 0
		while c.has_pending_offer() and guard < F.ROUTE_INDEX_MAX:
			guard += 1
			var pv := c.get_patronage_view()
			var next: Dictionary = pv["next"]
			_check(bool(pv["on_route"]) and bool(next.get("in_hand", false)), "the route's card is suggested and in the hand")
			if not c.choose_card(c.get_offer_view()["token"], str(next.get("card", ""))):
				_check(false, "claim %s: %s" % [next.get("card", ""), c.get_card_errors()])
				return
		var pv := c.get_patronage_view()
		if bool(pv["founded"]) and int(pv["subsidy"]["current"]) != F.SUGGESTED_SUBSIDY and str(pv["subsidy"]["blocker"]).is_empty():
			_check(c.apply_suggested_subsidy(), "the suggested subsidy: %s" % [c.get_church_errors()])
		if str(c.get_patronage_view()["status"]) != "active":
			break
		_check(c.apply_patronage_suggestion(), "the suggested plan before Seal %d" % (seals + 1))
		if not c.seal(c.get_seal_token()):
			_check(false, "practice Seal %d: %s" % [seals + 1, c.get_errors()])
			return
		seals += 1
	var final := c.get_patronage_view()
	print("test_p21_patronage: controller route seals=%d status=%s" % [seals, final["status"]])
	_eq(final["status"], "complete", "the guided route completes through the controller")
	for o in final["objectives"]:
		_check(bool(o["done"]), "objective done: " + str(o["id"]))
	_check(not c.can_seal() and not c.seal(c.get_seal_token()), "no Seal after completion")
	_check(bool(c.get_church_view()["irreversible"]) and str(c.get_church_view()["status"]) == "controlled", "the Church stays controlled")
	_check(c.get_award().is_empty() and c.get_award_preview() == -1 and c.get_records().is_empty(), "no Legacy Points and no record")
	_eq(c.get_profile_view()["achievements"], D.no_achievements(), "no achievement")
	for sub in ["normal", "records", "profile", PC.PATRONAGE_RECORD_DIR, PC.PATRONAGE_PROFILE_DIR]:
		_eq(_files(dir + "/" + sub), 0, "practice writes nothing in " + sub)
	# Restarts: the same hand, older attempts archived, active files bounded.
	var total_before := _files(dir + "/holy_patronage") + _files(dir + "/holy_patronage/" + Practice.ARCHIVE)
	t = Time.get_ticks_msec()
	for i in 4:
		_check(c.restart_challenge(c.get_seal_token()), "restart %d" % (i + 1))
		_eq(_ids(c.get_offer_view()), first_hand, "the same hand after restart %d" % (i + 1))
		_eq(c.get_patronage_view()["status"], "active", "active again after restart %d" % (i + 1))
	var restart_ms := Time.get_ticks_msec() - t
	var active := _files(dir + "/holy_patronage")
	var archived := _files(dir + "/holy_patronage/" + Practice.ARCHIVE)
	print("test_p21_patronage: restarts4_ms=%d active=%d archived=%d" % [restart_ms, active, archived])
	_check(archived > 0 and active + archived > total_before, "older attempts are archived, never deleted")
	_check(active <= 2 * Practice.KEEP_GROUPS, "the active practice files stay bounded (%d)" % active)
	# A failed preparation write is retried once.
	var io := FaultIO.new()
	var faulty := PC.new("holy_patronage", dir, io)
	_check(faulty.open(), "the practice reopens with a fault-injecting store")
	io.fail_write = true
	_check(not faulty.restart_challenge(faulty.get_seal_token()), "a restart whose write fails is not shown")
	io.fail_write = false
	if faulty.get_phase() == RunTx.Phase.SAVE_FAILED:
		_check(faulty.retry_save(), "retry the failed write, then prepare")
	_eq([faulty.get_phase(), faulty.get_patronage_view().get("status", "")], [RunTx.Phase.READY, "active"], "prepared after the retry")
	_eq(_ids(faulty.get_offer_view()), first_hand, "the same hand after the recovery")
	var cold := PC.new("holy_patronage", dir)
	t = Time.get_ticks_msec()
	_check(cold.open(), "a cold reopen after the recovery")
	print("test_p21_patronage: cold reopen after restarts ms=%d" % (Time.get_ticks_msec() - t))
	_eq(_ids(cold.get_offer_view()), first_hand, "the same prepared hand")
	var real := C.new("normal", dir)
	_check(real.open(), "P21 Normal in the same root")
	_eq(real.get_profile_view()["balance"], 0, "the real P21 profile is untouched by practice")
