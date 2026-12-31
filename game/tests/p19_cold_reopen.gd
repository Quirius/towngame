extends "res://tests/p18_cold_reopen.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p18_cold_reopen.gd. The P19 player scene
## is mounted with no path override. Never touch an existing player run.
## Every P4-P18 save, record and profile file must stay byte-identical.
##
## create: P19 Normal run 1 is opened through the menus; its opening
## generation (region, hand and the open Ambition) is on disk before the
## reveal is shown; no Ambition, card or Seal before Begin; Begin opens the
## Ambition choice (not the card); leaving to the menu and reopening shows the
## same open choice and token. The Ambition is left OPEN. The Ambition Trial
## is opened, Thriving population I is chosen through the dialog and three
## months of its suggested route are sealed; P19 Normal is unchanged by it.
## Then a real scene-change round trip: Archive -> P18 Normal (its own scene,
## save and rules) -> Android Back -> the P19 Archive menu.
## reopen: P19 Normal shows the SAME open choice and token and the same
## saved files (opening writes nothing); Thriving population I is chosen once
## through the dialog (the old token, a repeat and a later decline are
## refused, exactly one generation is written), a card is claimed and a month
## sealed, and a fresh controller reads the decision and the month back. The
## Trial shows the same goal and progress. The same round trip is repeated.
## Lines starting "Saved ", "region " and "p19 " must be identical in both
## processes (scripts/verify_p19.ps1 compares them).
const P19C := preload("res://app/p19_month_controller.gd")
const P19Text := preload("res://ui/p19_feedback.gd")
const P19_SCENE := "res://ui/p19_main.tscn"
const P19_EARLIER := ["user://towngame/p18/normal", "user://towngame/p18/guild_charter", "user://towngame/p18/records", "user://towngame/p18/profile",
	"user://towngame/p18/charter_records", "user://towngame/p18/charter_profile"]
## The genuine Trial route's fallback cards (tests/test_p19_controller.gd).
const P19_PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]
const P19_TRIAL_SEALS := 3


func _run() -> void:
	_suite = "cold p19"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P19C.P19_ROOT):
		printerr("Expected no P19 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p18/normal"):
		# Focused runs: make a genuine earlier P18 Normal settlement in the disposable data.
		var earlier := P18C.new("normal")
		_check(earlier.open(), "create earlier P18 Normal settlement")
	var history := _p19_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(P19_SCENE).instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P19 menu opens")
	await _menu_tap(ui, "Home_normal")
	var normal: P19C = ui.get_controller()
	_check(normal != null and normal.get_p19_key() == "normal" and not normal.is_practice(), "P19 Normal opens")
	if normal == null:
		quit(1)
		return
	_check_eq(normal.get_directory(), P19C.P19_ROOT + "/normal", "real P19 Normal slot path")
	if create:
		await _create_p19_normal(ui)
	normal = ui.get_controller()
	var key := Geo.region_key(normal.get_region_view())
	_check_eq(key, Geo.region_key(Geo.region_for_run(1)), "run 1's region from the stable seed derivation")
	print("region normal ", key)
	_print_p19("normal", normal)
	if not create:
		await _reopen_p19_normal(ui)
	var normal_files := _files(P19C.P19_ROOT + "/normal")
	await _leave_p19(ui)
	# The Ambition Trial: its own slot; P19 Normal is not touched.
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_ambition_trial")
	var trial: P19C = ui.get_controller()
	_check(trial != null and trial.is_trial() and trial.is_practice(), "the Ambition Trial opens in the P19 scene")
	if trial == null:
		quit(1)
		return
	_check_eq(trial.get_directory(), P19C.P19_ROOT + "/ambition_trial", "real Ambition Trial slot path")
	_check_eq(int(trial.get_run()["serial"]), P19C.TRIAL_SERIAL, "the fixed run number")
	print("region trial ", Geo.region_key(trial.get_region_view()))
	if create:
		await _create_p19_trial(ui, trial)
	_print_p19("trial", trial)
	if not create:
		await _reopen_p19_trial(ui, trial)
	_check_eq(_files(P19C.P19_ROOT + "/normal"), normal_files, "the Ambition Trial leaves P19 Normal unchanged")
	for sub in ["records", "profile", "trial_records", "trial_profile"]:
		_check_eq(_files(P19C.P19_ROOT + "/" + sub), [], "nothing is written in p19/" + sub)
	await _leave_p19(ui)
	await _unmount(ui)
	await _p19_round_trip()
	_check_eq(_p19_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p19 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


## create, P19 Normal: the pending reveal and Ambition; refused commands;
## Begin opens the Ambition (left open).
func _create_p19_normal(ui) -> void:
	var normal: P19C = ui.get_controller()
	var dir := normal.get_directory()
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 0, 0, 0],
		"P19 Normal run 1: no month yet, 0 LP, no record")
	_check(normal.is_region_reveal_pending() and normal.has_pending_ambition(), "the reveal, then the Ambition, before the first month")
	_check_eq(_files(dir).size(), 1, "the opening (region, hand and open Ambition) is saved before it is shown")
	var view := normal.get_ambition_view()
	_check(not normal.choose_ambition(view["token"], "thriving", 1), "no Ambition before Begin, even with the current token")
	var offer := normal.get_offer_view()
	_check(not normal.choose_card(offer["token"], _ids(offer)[0]), "no card before Begin")
	_check(not normal.can_seal() and not normal.seal(normal.get_seal_token()), "no Seal before Begin")
	_check_eq(_files(dir).size(), 1, "refused commands write nothing")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionBegin"), "the region reveal first")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "AmbitionOverlay") and not _visible(ui, "CardOverlay"), "Begin opens the Ambition choice, not the card")
	_check(_disabled(ui, "SealButton"), "the Seal stays off while the Ambition is open")
	_check(not normal.choose_card(offer["token"], _ids(offer)[0]), "no card before the Ambition")
	_check_eq(_files(dir).size(), 1, "still nothing written")
	var before := _ambition_line(normal)
	await _leave_p19(ui)
	await _menu_tap(ui, "Home_normal")
	normal = ui.get_controller()
	_check_eq(_ambition_line(normal), before, "the same open Ambition and token after leaving to the menu")
	_check_eq(_hand(normal.get_offer_view()), _hand(offer), "the same opening hand after leaving to the menu")
	_check_eq(_files(dir).size(), 1, "reopening writes nothing")


## reopen, P19 Normal: the open Ambition from the create process, decided once.
func _reopen_p19_normal(ui) -> void:
	var normal: P19C = ui.get_controller()
	var dir := normal.get_directory()
	_check(normal.has_pending_ambition(), "the Ambition is still open after a cold reopen")
	if not normal.has_pending_ambition():
		return
	var token: Dictionary = normal.get_ambition_view()["token"]
	_check_eq(int(token.get("generation", -1)), normal.get_seal_token(), "the token names the current generation")
	var files := _files(dir)
	await _tap_node(ui, "NavOverview")
	if _visible(ui, "RegionBegin"):
		await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "AmbitionOverlay"), "the open choice is shown again")
	await _tap_amb(ui, "AmbitionChoose_thriving_1")
	_check(_visible(ui, "ConfirmOverlay"), "the choice asks first")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	var view := normal.get_ambition_view()
	_check_eq([view["status"], view["family"], view["tier"]], ["chosen", "thriving", 1], "Thriving population I chosen after the cold reopen")
	_check_eq(_files(dir).size(), files.size() + 1, "exactly one decision generation")
	_check(not normal.choose_ambition(token, "trade", 1), "the old token is refused (no second decision)")
	_check(not normal.decline_ambition({"generation": normal.get_seal_token()}), "irrevocable: no later No Ambition")
	_check_eq(_files(dir).size(), files.size() + 1, "refused decisions write nothing")
	_check(_visible(ui, "CardOverlay"), "the first card follows the Ambition")
	var pick: String = _ids(normal.get_offer_view())[0]
	_check(await _claim_via_ui(ui, pick), "claim " + pick + " after the decision")
	_check(await _seal_via_ui(ui), "seal March 1250")
	var fresh := P19C.new("normal")
	_check(fresh.open(), "a fresh controller opens the slot")
	var saved := fresh.get_ambition_view()
	_check_eq([saved["status"], saved["family"], saved["tier"], int(saved["progress"]["months"])], ["chosen", "thriving", 1, 1],
		"the decision and the counted month are read back")


## create, the Ambition Trial: Thriving population I and three sealed months
## of its suggested route.
func _create_p19_trial(ui, trial: P19C) -> void:
	_check(trial.has_pending_ambition(), "the Trial's Ambition is open")
	await _tap_node(ui, "NavOverview")
	if _visible(ui, "RegionBegin"):
		await _tap_node(ui, "RegionBegin")
	await _tap_amb(ui, "AmbitionChoose_thriving_1")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq(trial.get_trial_view()["family"], "thriving", "Thriving population I chosen in the Trial")
	var route := PackedStringArray()
	var seals := 0
	while seals < P19_TRIAL_SEALS and trial.get_trial_view()["status"] == "active":
		var guard := 0
		while trial.has_pending_offer() and guard < 12:
			guard += 1
			var hint := trial.get_trial_card_hint()
			var view := trial.get_offer_view()
			var pick := _p19_pick(view, str(hint.get("card", "")))
			route.append("%d:%s" % [int(view["threshold"]), pick])
			if not await _claim_via_ui(ui, pick):
				_check(false, "the Trial claims " + pick)
				return
		await _tap_node(ui, "NavOverview")
		await _tap_node(ui, "TrialSuggestedPlan")
		if not await _seal_via_ui(ui):
			_check(false, "the Trial seals month %d" % (seals + 1))
			return
		seals += 1
	print("p19 route trial: ", " ".join(route), " -> ", JSON.stringify(trial.get_trial_view()))
	_check_eq(int(trial.get_ambition_view()["progress"]["months"]), P19_TRIAL_SEALS, "three survived Trial months counted")


## reopen, the Ambition Trial: the same goal and progress on Overview.
func _reopen_p19_trial(ui, trial: P19C) -> void:
	_check(not trial.has_pending_ambition() and trial.get_trial_view()["family"] == "thriving", "the chosen Trial goal after a cold reopen")
	_check_eq(int(trial.get_ambition_view()["progress"]["months"]), P19_TRIAL_SEALS, "the counted months after a cold reopen")
	await _tap_node(ui, "NavOverview")
	_check(_node(ui, "TrialCard") != null and (_node(ui, "TrialCard") as Control).visible, "the Trial goal on Overview")
	_check_eq(_text(ui, "TrialProgress"), P19Text.trial_short(trial.get_trial_view(), trial.get_ambition_view()), "the Trial progress line")


func _p19_pick(view: Dictionary, preferred: String) -> String:
	var ids := _ids(view)
	if not preferred.is_empty() and ids.has(preferred):
		return preferred
	for id in P19_PREFERRED:
		if ids.has(id):
			return str(id)
	return str(ids[0])


## The Ambition view without its blocker (which follows the session's reveal).
func _ambition_line(controller: P19C) -> String:
	var view := controller.get_ambition_view()
	view.erase("blocker")
	return JSON.stringify(view, "", true)


## Prints the lines both processes must reproduce exactly.
func _print_p19(slot: String, controller: P19C) -> void:
	print("Saved ", slot, " ", _p19_report(controller).sha256_text())
	var files := _files(controller.get_directory())
	if controller.is_trial():
		for name in _files(controller.get_directory() + "/verified_history"):
			files.append("verified_history/" + name)
	print("p19 files ", slot, ": ", ",".join(PackedStringArray(files)))
	var ids := PackedStringArray()
	for entry in controller.get_cards_view().get("history", []):
		ids.append("%d@%d:%s" % [int(entry["index"]), int(entry["threshold"]), str(entry["id"])])
	print("p19 cards ", slot, ": ", ",".join(ids))
	print("p19 offer ", slot, ": ", _hand(controller.get_offer_view()))
	print("p19 report ", slot, ": ", JSON.stringify(controller.get_last_outcome().get("record", {}), "", true).sha256_text())
	print("p19 ambition ", slot, ": ", _ambition_line(controller))


func _p19_report(controller: P19C) -> String:
	return _report(controller) + _ambition_line(controller) + JSON.stringify(controller.get_ambition_timeline(), "", true) \
		+ JSON.stringify(controller.get_trial_view(), "", true)


## Back to the menu; the Ambition and card dialogs are set aside first.
func _leave_p19(ui) -> void:
	if _visible(ui, "AmbitionOverlay"):
		await _tap_amb(ui, "AmbitionInspect")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "Scenarios")


## Taps a control of the Ambition dialog after scrolling it into view.
func _tap_amb(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "AmbitionScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control) and control.is_visible_in_tree():
		scroll.ensure_control_visible(control)
		await _frames(2)
	return await _tap_node(ui, node_name)


## Real SceneTree round trip: P19 Archive -> P18 Normal (its own scene, save
## and rules) -> Android Back -> P19 Archive.
func _p19_round_trip() -> void:
	change_scene_to_file(P19_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P19_SCENE, "P19 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p18")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P18_SCENE, "P18 Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P18_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller is P18C and not controller is P19C and controller.get_directory() == "user://towngame/p18/normal",
		"the existing P18 Normal save, directly, under the P18 rules")
	_check(current_scene.find_child("AmbitionOverlay", true, false) == null, "the P18 scene has no Ambition")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P19_SCENE, "Android Back really returns to P19")
	if current_scene != null and current_scene.scene_file_path == P19_SCENE:
		_check_eq(current_scene.current_view(), "archive", "on the Archive menu")
		current_scene.queue_free()
		await _frames(2)


func _p19_snapshot() -> Dictionary:
	var snapshot := _legacy_snapshot()
	for directory in P19_EARLIER:
		if DirAccess.dir_exists_absolute(directory):
			for file in DirAccess.get_files_at(directory):
				snapshot[directory + "/" + file] = FileAccess.get_sha256(directory + "/" + file)
	return snapshot
