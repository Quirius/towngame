extends "res://tests/p19_cold_reopen.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p19_cold_reopen.gd. The P20 player scene
## is mounted with no path override (the real user://towngame/p20 root, never
## an earlier one). Never touch an existing player run. Every P4-P19 save,
## record and profile file must stay byte-identical.
##
## create: P20 Normal run 1 on the fresh real profile is opened through the
## menus: no difficulty and no Ambition screen (both gates closed), nothing
## either can be forced through the controller; the region reveal, Begin,
## then the first card; one card is claimed and March 1250 is sealed. The
## Proving Ground is opened: the difficulty dialog comes first (the region
## hidden; no reveal, card or Seal before it), Back to menu keeps it open
## with the same token, and it is left OPEN. Then a real scene-change round
## trip: Archive -> P19 Normal (its own scene, save and rules) -> Android
## Back -> the P20 Archive menu.
## reopen: P20 Normal shows the same run and still no screen; one more month
## is sealed and a fresh controller reads both months back. The Proving
## Ground shows the SAME open difficulty and token; Hard is chosen once
## through the dialog (the old token and a repeat are refused, exactly one
## generation is written), then Begin, Thriving population I, the suggested
## card and plan and one Seal; a fresh controller reads Hard, the Ambition
## and the month back. The same round trip is repeated.
## Lines starting "Saved ", "region " and "p20 " (files, cards, offer,
## report, ambition, difficulty) must be identical in both processes
## (scripts/verify_p20.ps1 compares them).
const P20C := preload("res://app/p20_month_controller.gd")
const P20Text := preload("res://ui/p20_feedback.gd")
const P20_SCENE := "res://ui/p20_main.tscn"
const P20_EARLIER := ["user://towngame/p19/normal", "user://towngame/p19/ambition_trial", "user://towngame/p19/records", "user://towngame/p19/profile",
	"user://towngame/p19/trial_records", "user://towngame/p19/trial_profile"]
const P20_ARCHIVE := "verified_history"


func _run() -> void:
	_suite = "cold p20"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P20C.P20_ROOT):
		printerr("Expected no P20 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p18/normal"):
		var older := P18C.new("normal")
		_check(older.open(), "create earlier P18 Normal settlement")
	if create and not DirAccess.dir_exists_absolute("user://towngame/p19/normal"):
		# Focused runs: make a genuine earlier P19 Normal settlement in the disposable data.
		var earlier := P19C.new("normal")
		_check(earlier.open(), "create earlier P19 Normal settlement")
	var history := _p20_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(P20_SCENE).instantiate()
	_check_eq(ui.save_root, P20C.P20_ROOT, "the real P20 root, never an earlier one")
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P20 menu opens")
	await _menu_tap(ui, "Home_normal")
	var normal: P20C = ui.get_controller()
	_check(normal != null and normal.get_p20_key() == "normal" and not normal.is_practice(), "P20 Normal opens")
	if normal == null:
		quit(1)
		return
	_check_eq(normal.get_directory(), P20C.P20_ROOT + "/normal", "real P20 Normal slot path")
	if create:
		await _create_p20_normal(ui)
	normal = ui.get_controller()
	print("region normal ", Geo.region_key(normal.get_region_view()))
	_print_p20("normal", normal)
	if not create:
		await _reopen_p20_normal(ui)
	var normal_files := _files(P20C.P20_ROOT + "/normal")
	await _leave_p20(ui)
	# The Proving Ground: its own slot; P20 Normal is not touched.
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_difficulty_trial")
	var trial: P20C = ui.get_controller()
	_check(trial != null and trial.is_trial() and trial.is_practice(), "the Proving Ground opens in the P20 scene")
	if trial == null:
		quit(1)
		return
	_check_eq(trial.get_directory(), P20C.P20_ROOT + "/difficulty_trial", "real Proving Ground slot path")
	_check_eq(int(trial.get_run()["serial"]), P20C.P20_TRIAL_SERIAL, "the fixed run number")
	print("region trial ", Geo.region_key(trial.get_region_view()))
	if create:
		await _create_p20_trial(ui)
	trial = ui.get_controller()
	_print_p20("trial", trial)
	if not create:
		await _reopen_p20_trial(ui)
	_check_eq(_files(P20C.P20_ROOT + "/normal"), normal_files, "the Proving Ground leaves P20 Normal unchanged")
	for sub in ["records", "profile", "trial_records", "trial_profile"]:
		_check_eq(_files(P20C.P20_ROOT + "/" + sub), [], "nothing is written in p20/" + sub)
	for sub in ["ambition_trial", "guild_charter"]:
		_check(not DirAccess.dir_exists_absolute(P20C.P20_ROOT + "/" + sub), "no earlier slot key under the P20 root: " + sub)
	await _leave_p20(ui)
	await _unmount(ui)
	await _p20_round_trip()
	_check_eq(_p20_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p20 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


## create, P20 Normal on the fresh real profile: no gate screen; the reveal,
## Begin, the first card and one Seal.
func _create_p20_normal(ui) -> void:
	var normal: P20C = ui.get_controller()
	var dir := normal.get_directory()
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 0, 0, 0],
		"P20 Normal run 1: no month yet, 0 LP, no record")
	var difficulty := normal.get_difficulty_view()
	_check_eq([difficulty["level"], difficulty["pending"], difficulty["hard_open"], difficulty.has("options")], ["normal", false, false, false],
		"a fresh profile: Normal at once, no difficulty choice")
	var ambition := normal.get_ambition_view()
	_check(bool(ambition["locked"]) and not normal.has_pending_ambition(), "a fresh profile: no Ambition choice")
	_check_eq(_files(dir).size(), 1, "the opening is saved before it is shown")
	_check(not normal.choose_difficulty({"generation": normal.get_seal_token()}, "hard"), "Hard cannot be forced")
	_check(not normal.choose_ambition({"generation": normal.get_seal_token()}, "thriving", 1), "an Ambition cannot be forced")
	_check_eq(_files(dir).size(), 1, "refused commands write nothing")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "DifficultyOverlay") and not _visible(ui, "AmbitionOverlay"), "no gate screen")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionBegin"), "the region reveal first")
	_check(not _visible(ui, "AmbitionCard") and not _visible(ui, "DifficultyChip"), "no Ambition card and no difficulty chip")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "CardOverlay") and not _visible(ui, "AmbitionOverlay"), "Begin opens the card choice directly")
	var pick: String = _ids(normal.get_offer_view())[0]
	_check(await _claim_via_ui(ui, pick), "claim " + pick)
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check(await _seal_via_ui(ui), "seal March 1250")
	_check_eq(int(normal.get_run()["months"]), 1, "one month sealed")
	var before := _p20_report(normal)
	await _leave_p20(ui)
	await _menu_tap(ui, "Home_normal")
	_check_eq(_p20_report(ui.get_controller()), before, "the same run after leaving to the menu")


## reopen, P20 Normal: the same run, still no gate screen; one more month.
func _reopen_p20_normal(ui) -> void:
	var normal: P20C = ui.get_controller()
	_check(not normal.has_pending_difficulty() and bool(normal.get_ambition_view()["locked"]), "still no gate screen after a cold reopen")
	_check_eq(int(normal.get_run()["months"]), 1, "the month sealed in the first process")
	while normal.has_pending_offer() and _visible(ui, "CardOverlay"):
		var pick: String = _ids(normal.get_offer_view())[0]
		if not await _claim_via_ui(ui, pick):
			_check(false, "claim " + pick)
			return
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check(await _seal_via_ui(ui), "seal April 1250")
	var fresh := P20C.new("normal")
	_check(fresh.open(), "a fresh controller opens the slot")
	_check_eq([int(fresh.get_run()["months"]), fresh.get_difficulty_view()["level"], fresh.get_ambition_view()["locked"]], [2, "normal", true],
		"both months, Normal and no Ambition are read back")


## create, the Proving Ground: the difficulty first, left open.
func _create_p20_trial(ui) -> void:
	var trial: P20C = ui.get_controller()
	var dir := trial.get_directory()
	_check(trial.has_pending_difficulty() and trial.is_region_reveal_pending(), "the difficulty first, then the reveal")
	_check_eq(trial.get_trial_view()["status"], "active", "an active attempt")
	var files := _files(dir)
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "DifficultyOverlay"), "the difficulty dialog is shown")
	_check(not _visible(ui, "RegionCard") and not _visible(ui, "AmbitionOverlay") and not _visible(ui, "CardOverlay"), "the region, Ambition and cards wait")
	_check(_disabled(ui, "SealButton"), "no Seal before the difficulty")
	_check_eq(_text(ui, "DifficultySuggested_hard"), P20Text.face_badge("hard", true), "Hard is the suggested route")
	_check(not trial.acknowledge_region(), "no reveal before the difficulty")
	var offer := trial.get_offer_view()
	_check(not trial.choose_card(offer["token"], _ids(offer)[0]), "no card before the difficulty")
	_check(not trial.can_seal() and not trial.seal(trial.get_seal_token()), "no Seal before the difficulty")
	_check_eq(_files(dir), files, "refused commands write nothing")
	var before := _difficulty_line(trial)
	await _tap_node(ui, "DifficultyLeave")
	_check(_visible(ui, "ScenarioSelector"), "Back to menu leaves the open choice")
	_check_eq(ui.current_view(), "challenges", "leaving the trial returns to its challenge list")
	await _menu_tap(ui, "Challenge_difficulty_trial")
	_check_eq(_difficulty_line(ui.get_controller()), before, "the same open difficulty and token after leaving to the menu")
	_check_eq(_files(dir), files, "leaving and reopening write nothing")


## reopen, the Proving Ground: the open difficulty from the create process,
## decided once; then the Ambition, the suggested card and plan, one Seal.
func _reopen_p20_trial(ui) -> void:
	var trial: P20C = ui.get_controller()
	var dir := trial.get_directory()
	_check(trial.has_pending_difficulty(), "the difficulty is still open after a cold reopen")
	if not trial.has_pending_difficulty():
		return
	var token: Dictionary = trial.get_difficulty_view()["token"]
	_check_eq(int(token.get("generation", -1)), trial.get_seal_token(), "the token names the current generation")
	var files := _files(dir).size()
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "DifficultyOverlay"), "the open choice is shown again")
	await _tap_node(ui, "DifficultyChoose_hard")
	_check(_visible(ui, "ConfirmOverlay"), "the choice asks first")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq(trial.get_difficulty_view()["level"], "hard", "Hard chosen after the cold reopen")
	_check_eq(_files(dir).size(), files + 1, "exactly one decision generation")
	_check(not trial.choose_difficulty(token, "normal"), "the old token is refused (no second decision)")
	_check(not trial.choose_difficulty({"generation": trial.get_seal_token()}, "normal"), "irrevocable")
	_check_eq(_files(dir).size(), files + 1, "refused decisions write nothing")
	_check(not _visible(ui, "DifficultyOverlay") and _visible(ui, "RegionBegin"), "then the region reveal")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "AmbitionOverlay"), "then the Ambition")
	await _tap_amb(ui, "AmbitionChoose_thriving_1")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq(trial.get_trial_view()["family"], "thriving", "Thriving population I chosen")
	var guard := 0
	while trial.has_pending_offer() and guard < 12:
		guard += 1
		var hint := trial.get_trial_card_hint()
		var pick := _p19_pick(trial.get_offer_view(), str(hint.get("card", "")))
		if not await _claim_via_ui(ui, pick):
			_check(false, "the Proving Ground claims " + pick)
			return
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "TrialSuggestedPlan")
	_check(await _seal_via_ui(ui), "the Proving Ground seals its first month on Hard")
	_check_eq(trial.get_last_outcome().get("difficulty", {}).get("level", ""), "hard", "the month is a Hard month")
	var started := Time.get_ticks_msec()
	var fresh := P20C.new("difficulty_trial")
	_check(fresh.open(), "a fresh controller opens the practice slot")
	print("p20 timing trial cold_open_ms=%d" % (Time.get_ticks_msec() - started))
	_check_eq([fresh.get_difficulty_view()["level"], fresh.get_trial_view()["family"], int(fresh.get_run()["months"])], ["hard", "thriving", 1],
		"Hard, the Ambition and the month are read back")


## The difficulty view without its blocker (which follows the session).
func _difficulty_line(controller: P20C) -> String:
	var view := controller.get_difficulty_view()
	view.erase("blocker")
	return JSON.stringify(view, "", true)


## Prints the lines both processes must reproduce exactly.
func _print_p20(slot: String, controller: P20C) -> void:
	print("Saved ", slot, " ", _p20_report(controller).sha256_text())
	var files := _files(controller.get_directory())
	if controller.is_trial():
		for name in _files(controller.get_directory() + "/" + P20_ARCHIVE):
			files.append(P20_ARCHIVE + "/" + name)
	print("p20 files ", slot, ": ", ",".join(PackedStringArray(files)))
	var ids := PackedStringArray()
	for entry in controller.get_cards_view().get("history", []):
		ids.append("%d@%d:%s" % [int(entry["index"]), int(entry["threshold"]), str(entry["id"])])
	print("p20 cards ", slot, ": ", ",".join(ids))
	print("p20 offer ", slot, ": ", _hand(controller.get_offer_view()))
	print("p20 report ", slot, ": ", JSON.stringify(controller.get_last_outcome().get("record", {}), "", true).sha256_text())
	print("p20 ambition ", slot, ": ", _ambition_line(controller))
	print("p20 difficulty ", slot, ": ", _difficulty_line(controller))


func _p20_report(controller: P20C) -> String:
	return _p19_report(controller) + _difficulty_line(controller) + JSON.stringify(controller.get_world_pressure(), "", true)


## Back to the menu; an open difficulty choice leaves through its own button.
func _leave_p20(ui) -> void:
	if _visible(ui, "DifficultyOverlay"):
		await _tap_node(ui, "DifficultyLeave")
		return
	await _leave_p19(ui)


## Real SceneTree round trip: P20 Archive -> P19 Normal (its own scene, save
## and rules) -> Android Back -> P20 Archive.
func _p20_round_trip() -> void:
	change_scene_to_file(P20_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P20_SCENE, "P20 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p19")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P19_SCENE, "P19 Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P19_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller is P19C and not controller is P20C and controller.get_directory() == "user://towngame/p19/normal",
		"the existing P19 Normal save, directly, under the P19 rules")
	_check(current_scene.find_child("DifficultyOverlay", true, false) == null, "the P19 scene has no difficulty")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P20_SCENE, "Android Back really returns to P20")
	if current_scene != null and current_scene.scene_file_path == P20_SCENE:
		_check_eq(current_scene.current_view(), "archive", "on the Archive menu")
		current_scene.queue_free()
		await _frames(2)


func _p20_snapshot() -> Dictionary:
	var snapshot := _p19_snapshot()
	for directory in P20_EARLIER:
		if DirAccess.dir_exists_absolute(directory):
			for file in DirAccess.get_files_at(directory):
				snapshot[directory + "/" + file] = FileAccess.get_sha256(directory + "/" + file)
	return snapshot
