extends "res://tests/test_p10_ui_flow.gd"
## Mount the configured P11 player scene with only the save location, storage,
## route handler and viewport injected. Same paired touch and emulated mouse
## stream as the P4-P10 suites; the P6 popup and scroll helpers and the P10
## score checks are reused.
##
## Routes. A menu entry that opens an earlier scene calls the injected route
## handler instead of a real scene change; the suite then mounts that scene
## with the same one-shot entry (P11Route) in a test directory, checks that it
## opened the right settlement directly, and that its Back calls the route
## handler with the P11 menu. Real scene changes (with real user data) are
## covered by tests/p11_cold_reopen.gd under the verification script.
const P11 := preload("res://app/p11_month_controller.gd")
const LegacyRule := preload("res://domain/p11_legacy.gd")
const LegacyText := preload("res://ui/p11_feedback.gd")
const LegacyReplayScript := preload("res://app/p11_replay_diagnostic.gd")
const LegacyRoute := preload("res://ui/p11_route.gd")
const LegacyFaultIO := preload("res://tests/p11_profile_fault_io.gd")
const LegacyCodec := preload("res://persistence/p11_generation_codec.gd")
const LegacyPrep := preload("res://app/p11_legacy_challenge.gd")
const P9Opening := preload("res://domain/p9_state.gd")
const P11UI := preload("res://ui/p11_main_ui.gd")
const P11_SCENE := "res://ui/p11_main.tscn"
const CHALLENGES := ["legacy", "scoring", "governance", "compound", "crisis", "winter", "heating", "construction"]
const ARCHIVED := ["p10", "p9", "p8", "p7", "p6", "p5"]

var _routes: Array = []


func _run() -> void:
	_suite = "test_p11_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), P11_SCENE, "player entry is P11")
	for scene in [P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE, "res://ui/p4_main.tscn"]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _menus_p11()
	await _routes_p11()
	await _legacy_challenge_p11()
	await _normal_legacy_p11()
	await _award_failure_p11()
	await _debug_p11()
	await _layout_p11(BASE, 1.0, Vector4.ZERO)
	await _layout_p11(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p11(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout_p11(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


func _on_route(scene: String, entry: Dictionary) -> void:
	_routes.append([scene, entry])


func _launch_p11(dir: String, view: Vector2 = BASE, scale: float = 1.0, insets: Vector4 = Vector4.ZERO, io: StorageIO = null):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	root.add_child(viewport)
	var scene: PackedScene = load(ProjectSettings.get_setting("application/run/main_scene"))
	var ui = scene.instantiate()
	ui.setup(null, _on_quit_requested, scale, insets)
	ui.save_root = dir
	ui.storage_io = io
	ui.legacy_handler = _on_legacy
	ui.current_handler = _on_current
	ui.route_handler = _on_route
	viewport.add_child(ui)
	await _frames(4)
	_check(_visible(ui, "ScenarioSelector") and not _visible(ui, "SealButton"), "the menu is the opening page")
	_check(ui.get_controller() == null, "the menu opens no save")
	return ui


func _p11(ui) -> P11:
	return ui.get_controller() as P11


## Taps a menu control, scrolled into view inside the menu scroller first.
func _tap_menu(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control) and control.is_visible_in_tree():
		scroll.ensure_control_visible(control)
		await _frames(2)
		_check(scroll.get_global_rect().grow(1.0).encloses(control.get_global_rect()), "%s fully visible in the menu before a tap" % node_name)
	return await _tap_node(ui, node_name)


func _menu_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "challenge", "profile", "records", "challenge_profile", "challenge_records"]:
		if DirAccess.dir_exists_absolute(dir + "/" + sub):
			count += DirAccess.get_files_at(dir + "/" + sub).size()
	return count


func _menus_p11() -> void:
	var dir := _fresh_dir("p11_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	for key in ["Home_normal", "Home_legacy", "Home_challenges", "Home_archive"]:
		_check(_visible(ui, key), "top menu offers " + key)
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check(not _visible(ui, "MenuBack"), "no Back on the top menu")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh real profile has 0 LP")
	_check(not _visible(ui, "DebugPage") and not _visible(ui, "ReplayRun"), "no debug clutter on the menus")
	await _tap_menu(ui, "Home_challenges")
	_check_eq([ui.current_view(), _text(ui, "MenuTitle")], ["challenges", "Challenges"], "one Challenges menu")
	var titles := []
	for id in CHALLENGES:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles, ["Legacy challenge", "Score challenge", "Governance challenge", "Compound crisis", "Political crisis", "Hard winter",
		"Heating shortage", "Construction"], "descriptive challenge labels in order")
	for id in CHALLENGES:
		_check(not _text(ui, "Challenge_%s_info" % id).is_empty(), "each challenge is described: " + id)
	_check(_node(ui, "Choose_legacy") == null and _node(ui, "BackToCurrent") == null, "no nested historical selector")
	_check(_visible(ui, "MenuBack"), "Back on a menu")
	await _tap_menu(ui, "MenuBack")
	_check_eq(ui.current_view(), "home", "Back returns to the top")
	await _tap_menu(ui, "Home_archive")
	_check_eq(ui.current_view(), "archive", "the Archive")
	_check_has(_text(ui, "MenuTitle"), "earlier Normal settlements", "the Archive is named plainly")
	for id in ARCHIVED:
		_check(_visible(ui, "Archive_" + id) or _node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
	ui.go_back()
	await _frames(2)
	_check_eq(ui.current_view(), "home", "Android Back on a menu returns to the top")
	await _tap_menu(ui, "Home_legacy")
	_check_eq(ui.current_view(), "legacy", "the Legacy screen")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyBadge")], ["0 LP", "REAL PROFILE"], "real profile balance")
	_check_eq(_text(ui, "LegacyPlay"), "Start first settlement", "no settlement yet")
	for talent in LegacyRule.TALENTS:
		_check_eq(_text(ui, "TalentRank_" + talent), "Rank 0 of 5", talent + " at rank 0")
		_check_eq(_text(ui, "Buy_" + talent), "Buy rank 1 · 5 LP", talent + " next price")
		_check(_disabled(ui, "Buy_" + talent), talent + " cannot be bought with 0 LP")
		_check_has(_text(ui, "TalentReason_" + talent), "Needs 5 LP; you have 0.", talent + " disabled reason")
	_check_has(_text(ui, "TalentBenefit_food"), "Next rank: +1% Food from work every month for 5 LP", "benefit of the next rank")
	_check_has(_text(ui, "TalentBenefit_preparedness"), "+5 Food when a settlement starts", "Preparedness benefit")
	_check_eq(_menu_files(dir), 0, "menus and the Legacy screen create no run and write nothing")
	ui.go_back()
	await _frames(2)
	ui.go_back()
	_check_eq(_quit_calls, 1, "Back on the top menu asks to close")
	await _unmount(ui)
	# Re-entry from an earlier scene: the menu named in the one-shot entry.
	LegacyRoute.offer(self, P11_SCENE, "", "", "challenges")
	ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "challenges", "returning from a challenge shows the Challenges menu")
	await _unmount(ui)
	ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the entry is used once")
	await _unmount(ui)


## Mounts scene with the route entry (as the real scene change would).
func _mount_routed(scene_path: String, key: String, view: String, dir: String):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(scene_path).instantiate()
	ui.setup(null, _on_quit_requested, 1.0, Vector4.ZERO)
	ui.save_root = dir
	ui.current_handler = _on_current
	if "legacy_handler" in ui:
		ui.legacy_handler = _on_legacy
	ui.route_handler = _on_route
	LegacyRoute.offer(self, scene_path, key, P11_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


func _routes_p11() -> void:
	var dir := _fresh_dir("p11_routes")
	var ui = await _launch_p11(dir)
	var entries := []
	for entry in P11UI.CHALLENGE_ENTRIES:
		if not (entry[3] as String).is_empty():
			entries.append(["Challenge_" + entry[0], entry[3], entry[4], "challenges"])
	for entry in P11UI.ARCHIVE_ENTRIES:
		entries.append(["Archive_" + entry[0], entry[3], "normal", "archive"])
	_check_eq(entries.size(), 13, "seven earlier challenges and six archived Normal settlements")
	for entry in entries:
		await _tap_menu(ui, "Home_challenges" if entry[3] == "challenges" else "Home_archive")
		var before := _routes.size()
		await _tap_menu(ui, entry[0])
		_check_eq(_routes.size(), before + 1, entry[0] + " leaves for its own scene")
		if _routes.size() != before + 1:
			continue
		var route: Array = _routes.back()
		_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[1], entry[2], P11_SCENE, entry[3]], entry[0] + " route")
		ui.go_back()
		await _frames(2)
	await _unmount(ui)
	# Each earlier scene opens the settlement directly and its Back returns here.
	for entry in entries:
		var save := _fresh_dir("p11_route_" + (entry[0] as String).to_lower())
		var old = await _mount_routed(entry[1], entry[2], entry[3], save)
		var controller = old.get_controller()
		_check(controller != null, entry[0] + " opened directly")
		_check(not _visible(old, "ScenarioSelector") and _visible(old, "SealButton"), entry[0] + " shows the settlement, not a selector")
		if controller == null:
			await _unmount(old)
			continue
		_check_eq(controller.get_directory(), save + "/" + entry[2], entry[0] + " uses its own unchanged save")
		var token: int = controller.get_seal_token()
		_check(await _seal_via_ui(old), entry[0] + " can be played")
		_check_eq(controller.get_seal_token(), token + 1, entry[0] + " seals once")
		_check(_visible(old, "RestartScenario"), entry[0] + " keeps its restart")
		var before := _routes.size()
		await _tap_node(old, "Scenarios")
		_check_eq(_routes.size(), before + 1, entry[0] + " Back returns to the P11 menu")
		if _routes.size() == before + 1:
			_check_eq([_routes.back()[0], _routes.back()[1].view], [P11_SCENE, entry[3]], entry[0] + " returns to " + entry[3])
		_check_eq(_quit_calls, 1, entry[0] + " Back never quits")
		await _unmount(old)
		# Save continuity: the same month after the next direct opening, and
		# Android Back returns too.
		old = await _mount_routed(entry[1], entry[2], entry[3], save)
		_check(old.get_controller() != null and old.get_controller().get_seal_token() == token + 1, entry[0] + " continues from its save")
		before = _routes.size()
		old.go_back()
		await _frames(2)
		_check_eq(_routes.size(), before + 1, entry[0] + " Android Back returns to the P11 menu")
		await _unmount(old)
	# Without an entry an earlier scene is exactly its old selector.
	var plain = load(P8_SCENE).instantiate()
	plain.setup(null, _on_quit_requested, 1.0, Vector4.ZERO)
	plain.save_root = _fresh_dir("p11_plain")
	plain.legacy_handler = _on_legacy
	plain.current_handler = _on_current
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	viewport.add_child(plain)
	await _frames(4)
	_check(_visible(plain, "ScenarioSelector") and plain.get_controller() == null, "the P8 scene alone keeps its selector")
	await _unmount(plain)


func _legacy_challenge_p11() -> void:
	var dir := _fresh_dir("p11_legacy_challenge")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_legacy")
	var controller := _p11(ui)
	_check(controller != null and controller.is_practice() and controller.is_prepared_turn(), "the Legacy challenge opens on its prepared turn")
	_check_eq(controller.get_directory(), dir + "/challenge", "its own practice slot")
	_check_has(_text(ui, "ScenarioTitle"), "Legacy challenge · run 1  ·  PRACTICE", "practice is explicit")
	_check_has(_text(ui, "Objective"), "Seal the prepared plan", "the route is explained")
	_check(_visible(ui, "LegacyCard") and _visible(ui, "LegacyCardPrepared"), "the prepared plan is flagged")
	_check_eq(_text(ui, "RestartScenario"), "Restart challenge", "the challenge restarts")
	var total := controller.get_score()
	_check(total > 0, "with a scored history")
	_check_score_card(ui, "prepared turn")
	await _seal_exact(ui)
	_check(controller.is_terminal() and _visible(ui, "RunEndCard"), "the prepared Seal ends the run")
	_check_eq(_text(ui, "RunEndTitle"), "Overthrown · final score %s" % ChronicleFeedback.number(total), "the final surviving score")
	var lp := total / 100
	_check_has(_text(ui, "RunRecord"), "earned %d LP once in the practice profile" % lp, "the award, once, practice only")
	_check_eq(_text(ui, "NewRun"), "Start next settlement", "the next settlement is explicit")
	_check_eq([DirAccess.dir_exists_absolute(dir + "/profile"), DirAccess.dir_exists_absolute(dir + "/records")], [false, false],
		"no practice record in the real profile")
	await _unmount(ui)
	# Reopen: exactly one award.
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_legacy")
	_check_eq(_p11(ui).get_profile_view().awards.size(), 1, "exactly one award after a reopen")
	_check_has(_text(ui, "RunRecord"), "earned %d LP once" % lp, "the same award")
	await _tap_node(ui, "OpenLegacy")
	_check_eq(ui.current_view(), "legacy", "Legacy talents opens the practice Legacy screen")
	_check_eq([_text(ui, "LegacyBadge"), _text(ui, "LegacyBalance")], ["PRACTICE", "%d LP" % lp], "the practice balance")
	_check_has(_text(ui, "LegacyRun"), "earned %d LP" % lp, "the finished run")
	_check(not _disabled(ui, "Buy_preparedness"), "Preparedness can be bought")
	await _tap_menu(ui, "Buy_preparedness")
	_check_has(_text(ui, "ConfirmLabel"), "for 5 LP", "the exact price is confirmed")
	_check_has(_text(ui, "ConfirmLabel"), "no refund or respec", "permanent")
	await _tap_node(ui, "ConfirmOk")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "TalentRank_preparedness")], ["%d LP" % (lp - 5), "Rank 1 of 5"], "5 LP spent on Preparedness")
	_check_eq(_text(ui, "Buy_preparedness"), "Buy rank 2 · 10 LP", "the next price")
	_check_eq(_text(ui, "LegacyPlay"), "Start next settlement", "then start the next settlement")
	await _tap_menu(ui, "LegacyPlay")
	controller = _p11(ui)
	_check(controller != null and not controller.is_terminal() and controller.get_run().serial == 2, "run 2 started explicitly")
	_check_eq([controller.get_baseline().stocks["food"], _text(ui, "HeaderMonth")], [P9Opening.establish("normal").town.stocks["food"] + 5, "Mar 1250"],
		"the next settlement starts with 5 more Food")
	_check_has(_text(ui, "LegacyCardRanks"), "Preparedness 1 (+5 Food when a settlement starts)", "the run's talents are shown")
	await _tap_node(ui, "Scenarios")
	_check_eq(ui.current_view(), "challenges", "Back from the Legacy challenge returns to Challenges")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq(_text(ui, "LegacyBalance"), "0 LP", "the real Legacy never changed")
	await _unmount(ui)
	# Restart: a fresh practice profile and the prepared start.
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_legacy")
	await _tap_node(ui, "RestartScenario")
	_check_has(_text(ui, "ConfirmLabel"), "0 LP and no talents", "the restart is explained")
	await _tap_node(ui, "ConfirmOk")
	_check(_p11(ui).is_prepared_turn() and _p11(ui).get_run().serial == 3 and _p11(ui).get_profile_view().balance == 0, "restarted at the prepared start")
	await _unmount(ui)


func _ended_normal_p11(name: String) -> Dictionary:
	var dir := _fresh_dir(name)
	var kind := LegacyReplayScript.make_kind("normal", LegacyRule.empty_ranks())
	var slot: Variant = kind.make_initial_state()
	var outcome := {}
	var errors: Array[String] = []
	for i in ChronicleReplay.SCHEDULE_LIMIT:
		if slot.is_finished():
			break
		var plan: Variant = kind.open_plan(slot, errors)
		plan.apply_edits(LegacyPrep.schedule_edits(slot), errors)
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			break
		slot = step.get_state()
		outcome = step.get_outcome()
	_check_eq(slot.status, "overthrown", "prepared P11 Normal run ended")
	var store := StoreScript.new(dir + "/normal", null, LegacyCodec.new("normal"))
	_check(store.write_generation(slot, outcome).is_committed(), "ended P11 run saved")
	return {"dir": dir, "slot": slot}


func _normal_legacy_p11() -> void:
	var active := _fresh_dir("p11_active")
	var ui = await _launch_p11(active)
	await _tap_menu(ui, "Home_normal")
	_check_eq([_p11(ui).get_directory(), _text(ui, "HeaderMonth"), _text(ui, "RestartScenario")], [active + "/normal", "Mar 1250", "Abandon run"], "Normal run 1")
	_check_has(_text(ui, "LegacyCardRanks"), "No talents in this run.", "no talents yet")
	await _tap_node(ui, "RestartScenario")
	_check_has(_text(ui, "ConfirmLabel"), "earns no record and no Legacy Points", "abandonment forfeits")
	_check_has(_text(ui, "ConfirmLabel"), "never abandons a run", "closing is not abandonment")
	await _tap_node(ui, "ConfirmCancel")
	await _tap_node(ui, "Scenarios")
	_check_eq(ui.current_view(), "home", "Back from Normal returns to the top menu")
	await _tap_menu(ui, "Home_legacy")
	_check_eq(_text(ui, "LegacyPlay"), "Continue settlement", "an active settlement continues")
	for talent in LegacyRule.TALENTS:
		_check(_disabled(ui, "Buy_" + talent), talent + " not during a run")
	_check_has(_text(ui, "LegacyStatus"), "is running", "why purchases wait")
	await _unmount(ui)
	var prepared := _ended_normal_p11("p11_ended")
	var total: int = prepared.slot.total
	ui = await _launch_p11(prepared.dir)
	await _tap_menu(ui, "Home_legacy")
	_check_eq(_text(ui, "LegacyBalance"), "%d LP" % (total / 100), "the ended run's award is saved by the Legacy screen")
	_check_has(_text(ui, "LegacyStatus"), "has ended and its Legacy Points are saved", "between settlements")
	_check_has(_text(ui, "LegacyRun"), "final score %s, earned %d LP" % [ChronicleFeedback.number(total), total / 100], "final score and LP earned")
	await _tap_menu(ui, "Buy_food")
	await _tap_node(ui, "ConfirmOk")
	_check_eq(_text(ui, "TalentRank_food"), "Rank 1 of 5", "Food yield rank 1")
	await _tap_menu(ui, "LegacyPlay")
	_check_eq([_p11(ui).get_run().serial, _p11(ui).get_talents().food], [2, 1], "the next settlement carries the new rank")
	await _unmount(ui)
	ui = await _launch_p11(prepared.dir)
	await _tap_menu(ui, "Home_legacy")
	_check_eq(_text(ui, "LegacyBalance"), "%d LP" % (total / 100 - 5), "one award, one purchase after a reopen")
	await _unmount(ui)


func _award_failure_p11() -> void:
	var prepared := _ended_normal_p11("p11_award_fault")
	var io := LegacyFaultIO.new()
	io.fail_profile = true
	var ui = await _launch_p11(prepared.dir, BASE, 1.0, Vector4.ZERO, io)
	await _tap_menu(ui, "Home_normal")
	_check_has(_text(ui, "RunRecord"), "are not saved yet", "an unsaved award is shown")
	_check(_visible(ui, "RetryRecord") and _text(ui, "RetryRecord") == "Save Legacy Points again", "it can be saved again")
	await _tap_and_answer(ui, "NewRun", true)
	_check_eq(_p11(ui).get_run().serial, 1, "no next settlement before the award")
	io.fail_profile = false
	await _tap_node(ui, "RetryRecord")
	_check_has(_text(ui, "RunRecord"), "earned %d LP once" % (prepared.slot.total / 100), "saved on retry")
	await _tap_and_answer(ui, "NewRun", true)
	_check_eq(_p11(ui).get_run().serial, 2, "then the next settlement starts")
	await _unmount(ui)


func _debug_p11() -> void:
	var ui = await _launch_p11(_fresh_dir("p11_debug"))
	await _tap_menu(ui, "Home_normal")
	await _tap_node(ui, "NavDebug")
	for run in ["LegacyReplayRun", "ChronicleReplayRun", "PolicyReplayRun", "CrisisReplayRun", "PoliticalReplayRun", "SeasonReplayRun", "ReplayRun"]:
		_check(_visible(ui, run), "replay on Debug: " + run)
	_check_has(_text(ui, "SaveStatus"), "p11 legacy: ", "Legacy facts on Debug")
	await _tap_node(ui, "LegacyReplayRun")
	for i in 4000:
		if not ui.get_legacy_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	var status := _text(ui, "LegacyReplayStatus")
	var pinned := not LegacyReplayScript.PINNED_SHA256.is_empty()
	_check(status.contains("MATCH (" if pinned else "SELF-MATCH (") and not status.contains("FAIL"), "legacy replay status: " + status)
	_check(ui.get_legacy_replay_result().get("complete", false), "legacy replay complete")
	_check_eq(_finals(_controller(ui).get_directory()), 1, "replays never write a save")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "LegacyReplayRun"), "no replay controls on Overview")
	await _unmount(ui)


func _layout_p11(view: Vector2, scale: float, insets: Vector4) -> void:
	var dir := _fresh_dir("p11_layout")
	var ui = await _launch_p11(dir, view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for control in ["Home_normal", "Home_legacy", "Home_challenges", "Home_archive", "MenuTitle"]:
		_check(safe.encloses(_node(ui, control).get_global_rect()), "top menu fits %s at %s" % [control, view])
		if control.begins_with("Home_"):
			_check((_node(ui, control) as Control).get_global_rect().size.y >= 44.0 * scale - 1.0, "%s is a full touch target at %s" % [control, view])
	await _tap_menu(ui, "Home_challenges")
	_check(safe.encloses(_node(ui, "MenuBack").get_global_rect()), "Back fits at %s" % view)
	var menu := _node(ui, "MenuScroll") as ScrollContainer
	_check(_node(ui, "MenuPages").get_combined_minimum_size().x <= menu.size.x + 1, "no horizontal clipping in Challenges at %s" % view)
	for id in CHALLENGES:
		var button := _node(ui, "Challenge_" + id) as Control
		menu.ensure_control_visible(button)
		await _frames(2)
		_check(safe.encloses(button.get_global_rect()) and button.get_global_rect().size.y >= 44.0 * scale - 1.0, "challenge %s reachable and touchable at %s" % [id, view])
	var bar := menu.get_v_scroll_bar()
	if bar.max_value - bar.page > 1:
		menu.scroll_vertical = 0
		await _frames(2)
		var point := menu.get_global_rect().get_center()
		await _swipe(ui, point, Vector2(0, -18 * scale), 3, Vector2(0, -900 * scale))
		var after := menu.scroll_vertical
		await _frames(7)
		_check(after > 0 and menu.scroll_vertical > after, "the Challenges menu coasts after a swipe at %s" % view)
		_check_eq(ui.current_view(), "challenges", "a swipe over the menu never taps an entry")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	for talent in LegacyRule.TALENTS:
		var buy := _node(ui, "Buy_" + talent) as Control
		menu.ensure_control_visible(buy)
		await _frames(2)
		_check(safe.encloses(buy.get_global_rect()), "talent %s fits at %s" % [talent, view])
	_check(_node(ui, "MenuPages").get_combined_minimum_size().x <= menu.size.x + 1, "no horizontal clipping on Legacy at %s" % view)
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_legacy")
	for nav in ["NavChronicle", "NavGovernance", "NavProjects", "NavPeople", "NavEconomy", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		for fixed in ["TopBar", "Scroll", "NavRail", "Scenarios", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s rect=%s bounds=%s" % [nav, fixed, view, _node(ui, fixed).get_global_rect(), safe])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping " + nav)
	var card := _node(ui, "LegacyCard") as Control
	_check(card.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "Legacy card fits at %s" % view)
	await _seal_via_ui(ui)
	await _check_modal_scroll(ui, view, scale, insets, view.y < 700.0)
	await _unmount(ui)
