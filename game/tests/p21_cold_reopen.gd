extends "res://tests/p20_cold_reopen.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p20_cold_reopen.gd. The P21 player scene
## is mounted with no path override (the real user://towngame/p21 root, never
## an earlier one). Never touch an existing player run. Every P4-P20 save,
## record and profile file must stay byte-identical.
##
## create: P21 Normal run 1 on the fresh real profile: the reveal, Begin, the
## first card, no Church card or control, one Seal. Holy Patronage is opened:
## prepared at once (no founding screen, the preparation timed), the route's
## cards are claimed through the dialog up to the Church milestone, whose
## hand is left PENDING.
## reopen: P21 Normal shows the same run; one more month. Holy Patronage shows
## the SAME pending Church hand (fast warm start timed); the Church is claimed
## through the dialog, the suggested subsidy saved, the suggested plan and one
## Seal; a fresh controller reads the Church, the subsidy and the Church
## month back. Then a real scene-change round trip: P21 Archive -> P20 Normal
## (its own scene, save and rules) -> Android Back -> the P21 Archive menu.
## Lines starting "Saved ", "region " and "p21 " must be identical in both
## processes (the Stage C verifier compares them; Dot compares them by hand in
## Stage B).
const P21C := preload("res://app/p21_month_controller.gd")
const P21P := preload("res://app/p21_patronage_controller.gd")
const P21F := preload("res://app/p21_patronage_fixture.gd")
const P21_SCENE := "res://ui/p21_main.tscn"
const P21_EARLIER := ["user://towngame/p20/normal", "user://towngame/p20/difficulty_trial", "user://towngame/p20/records", "user://towngame/p20/profile",
	"user://towngame/p20/trial_records", "user://towngame/p20/trial_profile"]


func _run() -> void:
	_suite = "cold p21"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P21C.P21_ROOT):
		printerr("Expected no P21 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p20/normal"):
		# Focused runs: make a genuine earlier P20 Normal settlement in the disposable data.
		var earlier := P20C.new("normal")
		_check(earlier.open(), "create earlier P20 Normal settlement")
	_check(P21F.has_route(), "the Holy Patronage route is chosen")
	var history := _p21_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(P21_SCENE).instantiate()
	_check_eq(ui.save_root, P21C.P21_ROOT, "the real P21 root, never an earlier one")
	viewport.add_child(ui)
	await _frames(3)
	await _menu_tap(ui, "Home_normal")
	var normal: P21C = ui.get_controller()
	_check(normal != null and normal.get_p21_key() == "normal" and not normal.is_practice(), "P21 Normal opens")
	if normal == null:
		quit(1)
		return
	_check_eq(normal.get_directory(), P21C.P21_ROOT + "/normal", "real P21 Normal slot path")
	if create:
		await _create_p21_normal(ui)
	normal = ui.get_controller()
	_print_p21("normal", normal)
	if not create:
		await _reopen_p21_normal(ui)
	var normal_files := _files(P21C.P21_ROOT + "/normal")
	await _leave_p20(ui)
	await _menu_tap(ui, "Home_challenges")
	var started := Time.get_ticks_msec()
	await _menu_tap(ui, "Challenge_holy_patronage")
	var open_ms := Time.get_ticks_msec() - started
	var pat: P21P = ui.get_controller()
	_check(pat != null and pat.is_patronage() and pat.is_practice(), "Holy Patronage opens in the P21 scene")
	if pat == null:
		quit(1)
		return
	print("cold p21 timing patronage %s_open_ms=%d %s" % [mode[0], open_ms, JSON.stringify(pat.get_patronage_stats())])
	_check_eq(pat.get_directory(), P21C.P21_ROOT + "/holy_patronage", "real practice slot path")
	if create:
		await _create_p21_patronage(ui)
	pat = ui.get_controller()
	_print_p21("patronage", pat)
	if not create:
		await _reopen_p21_patronage(ui)
	_check_eq(_files(P21C.P21_ROOT + "/normal"), normal_files, "the practice leaves P21 Normal unchanged")
	for sub in ["records", P21P.PATRONAGE_RECORD_DIR, P21P.PATRONAGE_PROFILE_DIR]:
		_check_eq(_files(P21C.P21_ROOT + "/" + sub), [], "nothing is written in p21/" + sub)
	await _leave_p20(ui)
	await _unmount(ui)
	await _p21_round_trip()
	_check_eq(_p21_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p21 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


func _create_p21_normal(ui) -> void:
	var normal: P21C = ui.get_controller()
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance], [1, 0, 0], "P21 Normal run 1: no month yet, 0 LP")
	_check(not normal.has_church() and not normal.set_church_subsidy({"generation": normal.get_seal_token()}, 1), "no Church and no subsidy at the opening")
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "RegionBegin")
	var pick: String = _ids(normal.get_offer_view())[0]
	_check(await _claim_via_ui(ui, pick), "claim " + pick)
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "ChurchCard"), "no Church card before a founding")
	_check(await _seal_via_ui(ui), "seal March 1250")


func _reopen_p21_normal(ui) -> void:
	var normal: P21C = ui.get_controller()
	_check_eq(int(normal.get_run()["months"]), 1, "the month sealed in the first process")
	while normal.has_pending_offer() and _visible(ui, "CardOverlay"):
		if not await _claim_via_ui(ui, _ids(normal.get_offer_view())[0]):
			_check(false, "claim a card")
			return
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check(await _seal_via_ui(ui), "seal April 1250")
	var fresh := P21C.new("normal")
	_check(fresh.open() and int(fresh.get_run()["months"]) == 2, "a fresh controller reads both months back")


## create: the route's cards up to the Church milestone, left pending.
func _create_p21_patronage(ui) -> void:
	var pat: P21P = ui.get_controller()
	_check_eq(pat.get_patronage_view()["status"], "active", "prepared at once")
	_check(not pat.has_pending_difficulty() and bool(pat.get_ambition_view()["locked"]) and not pat.is_region_reveal_pending(), "no founding screen")
	var guard := 0
	while pat.has_pending_offer() and guard < P21F.ROUTE_INDEX_MAX:
		guard += 1
		var next: Dictionary = pat.get_patronage_view()["next"]
		if str(next.get("card", "")) == "church":
			break
		if not await _claim_via_ui(ui, str(next.get("card", ""))):
			_check(false, "claim the route card " + str(next.get("card", "")))
			return
	_check(_ids(pat.get_offer_view()).has("church") and _visible(ui, "CardOverlay"), "the Church hand is pending and shown")


## reopen: the same pending Church hand; the Church, the subsidy, one Seal.
func _reopen_p21_patronage(ui) -> void:
	var pat: P21P = ui.get_controller()
	_check(_visible(ui, "CardOverlay") and _ids(pat.get_offer_view()).has("church"), "the pending Church hand after a cold reopen")
	if not await _claim_via_ui(ui, "church"):
		_check(false, "claim the Parish church")
		return
	var guard := 0
	while pat.has_pending_offer() and guard < P21F.ROUTE_INDEX_MAX:
		guard += 1
		if not await _claim_via_ui(ui, str(pat.get_patronage_view()["next"].get("card", ""))):
			_check(false, "claim the next route card")
			return
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "ChurchCard"), "the Church card after the founding")
	if not _disabled(ui, "PatronageSubsidy"):
		await _tap_node(ui, "PatronageSubsidy")
		await _frames(2)
	_check_eq(int(pat.get_church_view()["subsidy"]), P21F.SUGGESTED_SUBSIDY, "the suggested subsidy is saved")
	await _tap_node(ui, "PatronageSuggestedPlan")
	_check(await _seal_via_ui(ui), "the first Church month seals")
	_check(not pat.get_last_outcome().get("church", {}).is_empty(), "the month has its Church report")
	var started := Time.get_ticks_msec()
	var fresh := P21P.new("holy_patronage")
	_check(fresh.open(), "a fresh controller opens the practice slot")
	print("cold p21 timing patronage fresh_controller_open_ms=%d" % (Time.get_ticks_msec() - started))
	_check_eq([fresh.get_church_view()["status"], fresh.get_church_view()["subsidy"]], ["independent", P21F.SUGGESTED_SUBSIDY], "the Church and its subsidy are read back")
	_check(not fresh.get_last_outcome().get("church", {}).is_empty(), "the last Church month is read back")


func _print_p21(slot: String, controller: P21C) -> void:
	print("Saved ", slot, " ", _p20_report(controller).sha256_text())
	var files := _files(controller.get_directory())
	if controller.is_practice():
		for name in _files(controller.get_directory() + "/" + P20_ARCHIVE):
			files.append(P20_ARCHIVE + "/" + name)
	print("p21 files ", slot, ": ", ",".join(PackedStringArray(files)))
	var ids := PackedStringArray()
	for entry in controller.get_cards_view().get("history", []):
		ids.append("%d@%d:%s" % [int(entry["index"]), int(entry["threshold"]), str(entry["id"])])
	print("p21 cards ", slot, ": ", ",".join(ids))
	print("p21 offer ", slot, ": ", _hand(controller.get_offer_view()))
	var church := controller.get_church_view()
	church.erase("blocker")
	print("p21 church ", slot, ": ", JSON.stringify(church, "", true))


## Real SceneTree round trip: P21 Archive -> P20 Normal (its own scene, save
## and rules) -> Android Back -> P21 Archive.
func _p21_round_trip() -> void:
	change_scene_to_file(P21_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P21_SCENE, "P21 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p20")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P20_SCENE, "P20 Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P20_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller is P20C and not controller is P21C and controller.get_directory() == "user://towngame/p20/normal",
		"the existing P20 Normal save, directly, under the P20 rules")
	_check(current_scene.find_child("ChurchCard", true, false) == null, "the P20 scene has no Church")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P21_SCENE, "Android Back really returns to P21")
	if current_scene != null and current_scene.scene_file_path == P21_SCENE:
		_check_eq(current_scene.current_view(), "archive", "on the Archive menu")
		current_scene.queue_free()
		await _frames(2)


func _p21_snapshot() -> Dictionary:
	var snapshot := _p20_snapshot()
	for directory in P21_EARLIER:
		if DirAccess.dir_exists_absolute(directory):
			for file in DirAccess.get_files_at(directory):
				snapshot[directory + "/" + file] = FileAccess.get_sha256(directory + "/" + file)
	return snapshot
