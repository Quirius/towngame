extends "res://tests/test_p6_ui_flow.gd"
## Run twice in different processes with the SAME new, disposable user data,
## after tests/p5_cold_reopen.gd ... p16_cold_reopen.gd. The P18 player scene
## is mounted with no path override. Never touch an existing player run.
## Every P4-P16 save, record and profile file must stay byte-identical.
##
## create: P18 Normal run 1 is opened through the menus; its opening
## generation (region and opening hand) is on disk before the reveal is
## shown; no card and no Seal before Begin; leaving to the menu and
## reopening shows the same region and hand. Begin, a reroll and a claim
## through the dialog and its confirmation (the old token and a repeated
## claim are refused, nothing extra is written), then Seals of the default
## plan until the next milestone card waits after a Seal. That card is left
## PENDING. The Charter Year is opened, its route (CHARTER_PREFER, idle
## adults to food when the forecast is short) claims the 40 card, seals to
## the 50-resident milestone and claims it, so its last generation is a
## post-Seal card commit; P18 Normal is unchanged by it. Then a real
## scene-change round trip: Archive -> P16 Normal (its own scene, save and
## rules) -> Android Back -> the P18 Archive menu.
## reopen: P18 Normal shows the SAME pending hand and token, the same saved
## files (opening a slot writes nothing), the claimed card and the sealed
## report; a stale token is refused, the card is claimed once (a repeat is
## refused), the report is unchanged after the claim and after a fresh
## controller reads it back. The Charter Year shows the same history and the
## Seal report read back from its own Seal file after the card commit. The
## same round trip is repeated.
## Lines starting "Saved ", "region " and "p18 " must be identical in both
## processes (scripts/verify_p18.ps1 compares them).
const P18C := preload("res://app/p18_month_controller.gd")
const P17 := preload("res://app/p17_month_controller.gd")
const P16 := preload("res://app/p16_month_controller.gd")
const Geo := preload("res://domain/p16_geography.gd")
const P18_SCENE := "res://ui/p18_main.tscn"
const P16_SCENE := "res://ui/p16_main.tscn"
const LEGACY := ["user://towngame/p4_active_run", "user://towngame/p5/normal", "user://towngame/p5/heating",
	"user://towngame/p5/construction", "user://towngame/p6/normal", "user://towngame/p6/winter",
	"user://towngame/p7/normal", "user://towngame/p7/crisis", "user://towngame/p8/normal", "user://towngame/p8/compound",
	"user://towngame/p9/normal", "user://towngame/p9/governance", "user://towngame/p10/normal", "user://towngame/p10/scoring",
	"user://towngame/p10/records", "user://towngame/p11/normal", "user://towngame/p11/challenge", "user://towngame/p11/records",
	"user://towngame/p11/profile", "user://towngame/p11/challenge_records", "user://towngame/p11/challenge_profile",
	"user://towngame/p12/normal", "user://towngame/p12/harvest", "user://towngame/p12/records", "user://towngame/p12/profile",
	"user://towngame/p13/normal", "user://towngame/p13/trade", "user://towngame/p13/records", "user://towngame/p13/profile",
	"user://towngame/p14/normal", "user://towngame/p14/production", "user://towngame/p14/records", "user://towngame/p14/profile",
	"user://towngame/p15/normal", "user://towngame/p15/research", "user://towngame/p15/records", "user://towngame/p15/profile",
	"user://towngame/p16/normal", "user://towngame/p16/geography", "user://towngame/p16/records", "user://towngame/p16/profile", "user://towngame/p17/normal", "user://towngame/p17/charter", "user://towngame/p17/records", "user://towngame/p17/profile"]
## The Charter Year route's card policy (tests/test_p18_ui_flow.gd).
const CHARTER_PREFER := ["cottages", "farm", "granary"]


func _run() -> void:
	_suite = "cold p18"
	var base := OS.get_environment("TOWNGAME_TEST_ROOT").replace("\\", "/").simplify_path()
	var actual := OS.get_user_data_dir().replace("\\", "/").simplify_path()
	var mode := OS.get_cmdline_user_args()
	if base.is_empty() or not base.get_file().begins_with("verify-") or not actual.begins_with(base + "/") \
			or mode.size() != 1 or mode[0] not in ["create", "reopen"]:
		printerr("Cold verification requires the isolated verification script.")
		quit(1)
		return
	var create := mode[0] == "create"
	if create and DirAccess.dir_exists_absolute(P18C.P18_ROOT):
		printerr("Expected no P18 saves in the disposable user directory.")
		quit(1)
		return
	if create and not DirAccess.dir_exists_absolute("user://towngame/p16/normal"):
		# Focused runs: make a genuine earlier P16 Normal settlement in the disposable data.
		var earlier := P16.new("normal")
		_check(earlier.open(), "create earlier P16 Normal settlement")
	if create and not DirAccess.dir_exists_absolute("user://towngame/p17/normal"):
		var earlier_p17 := P17.new("normal")
		_check(earlier_p17.open(), "create earlier P17 Normal settlement")
	var history := _legacy_snapshot()
	_check(not history.is_empty(), "earlier saves present")
	print("legacy ", JSON.stringify(history, "", true).sha256_text())
	var viewport := SubViewport.new()
	viewport.size = Vector2i(BASE)
	root.add_child(viewport)
	var ui = load(P18_SCENE).instantiate()
	viewport.add_child(ui)
	await _frames(3)
	_check_eq(ui.current_view(), "home", "the P18 menu opens")
	await _menu_tap(ui, "Home_normal")
	var normal: P18C = ui.get_controller()
	_check(normal != null and normal.get_p18_key() == "normal" and not normal.is_practice(), "P18 Normal opens")
	if normal == null:
		quit(1)
		return
	_check_eq(normal.get_directory(), P18C.P18_ROOT + "/normal", "real P18 Normal slot path")
	if create:
		await _create_normal(ui)
	normal = ui.get_controller()
	var key := Geo.region_key(normal.get_region_view())
	_check_eq(key, Geo.region_key(Geo.region_for_run(1)), "run 1's region from the stable seed derivation")
	print("region normal ", key)
	_print_slot("normal", normal)
	if not create:
		await _reopen_normal(ui)
	var normal_files := _files(P18C.P18_ROOT + "/normal")
	await _leave(ui)
	# The Charter Year: its own slot; P18 Normal is not touched.
	await _menu_tap(ui, "Home_challenges")
	await _menu_tap(ui, "Challenge_guild_charter")
	var charter: P18C = ui.get_controller()
	_check(charter != null and charter.is_charter() and charter.is_practice(), "the Charter Year opens in the P18 scene")
	if charter == null:
		quit(1)
		return
	_check_eq(charter.get_directory(), P18C.P18_ROOT + "/guild_charter", "real Charter Year slot path")
	_check_eq(int(charter.get_run()["serial"]), P18C.CHARTER_SERIAL, "the fixed run number")
	print("region charter ", Geo.region_key(charter.get_region_view()))
	if create:
		await _create_charter(ui, charter)
	else:
		_check(not charter.is_region_reveal_pending() and not charter.has_pending_offer(), "no reveal and no card waits after the route")
		await _tap_node(ui, "NavOverview")
		_check(_visible(ui, "CharterCard"), "the goal on Overview")
	_check_eq((charter.get_cards_view()["history"] as Array).size(), P18C.CHARTER_CARDS, "all 12 card claims present")
	var active_files := _files(charter.get_directory())
	var archived_files := _files(charter.get_directory() + "/verified_history")
	_check_eq(active_files.size() + archived_files.size(), 2 + int(charter.get_run().months) - 25 + int(charter.get_cards_view()["commits"]) - 8,
		"one retained file per opening, Seal and card commit across active and archive")
	_check_eq(active_files.size(), 4, "bounded active checkpoints after completed Guild route")
	var all_names := {}
	for name in active_files + archived_files:
		all_names[name] = true
	_check_eq(all_names.size(), active_files.size() + archived_files.size(), "no duplicate checkpoint names across active and archive")
	_check(charter.get_last_outcome().has("record"), "the Seal report survives the card commit")
	_print_slot("charter", charter)
	_check_eq(_files(P18C.P18_ROOT + "/normal"), normal_files, "the Charter Year leaves P18 Normal unchanged")
	for sub in ["records", "profile", "charter_records", "charter_profile"]:
		_check_eq(_files(P18C.P18_ROOT + "/" + sub), [], "nothing is written in p18/" + sub)
	await _leave(ui)
	await _unmount(ui)
	await _real_round_trip()
	_check_eq(_legacy_snapshot(), history, "all earlier generation bytes unchanged")
	print("cold p18 ", mode[0], ": ", _checks, " checks, ", _failures, " failures")
	quit(0 if _failures == 0 else 1)


## create, P18 Normal: the pending reveal, the opening hand, a reroll and a
## claim, then Seals until a milestone card waits after a Seal (left pending).
func _create_normal(ui) -> void:
	var normal: P18C = ui.get_controller()
	var dir := normal.get_directory()
	_check_eq([normal.get_run().serial, normal.get_run().months, normal.get_profile_view().balance, normal.get_records().size()], [1, 0, 0, 0],
		"P18 Normal run 1: no month yet, 0 LP, no record")
	_check(normal.is_region_reveal_pending(), "the reveal is pending before the first month")
	_check_eq(_files(dir).size(), 1, "the opening (region and hand) is saved before it is shown")
	var opening := normal.get_offer_view()
	_check(opening.size() > 0 and (opening["cards"] as Array).size() == 3, "the opening offer holds three cards")
	_check_eq([int(opening.get("threshold", 0)), int(opening.get("index", -1)), int(opening.get("hand", -1))], [40, 0, 0], "the founding milestone at 40, hand 1")
	_check(not normal.choose_card(opening["token"], _ids(opening)[0]), "no card before Begin, even with the current token")
	_check(not normal.can_seal() and not normal.seal(normal.get_seal_token()), "no Seal before Begin")
	_check_eq(_files(dir).size(), 1, "refused commands write nothing")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionBegin"), "the region reveal first")
	_check(not _visible(ui, "CardOverlay"), "no card choice before Begin")
	# Backing out to the menu and reopening never rerolls.
	var region := normal.get_region_view()
	await _leave(ui)
	await _menu_tap(ui, "Home_normal")
	normal = ui.get_controller()
	_check_eq(JSON.stringify(normal.get_region_view(), "", true), JSON.stringify(region, "", true), "the same region after leaving to the menu")
	_check_eq(_hand(normal.get_offer_view()), _hand(opening), "the same opening hand after leaving to the menu")
	_check_eq(_files(dir).size(), 1, "reopening writes nothing")
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "CardOverlay"), "Begin opens the card choice")
	_check(_disabled(ui, "SealButton"), "the Seal stays off while the card waits")
	# Reroll through the confirmation.
	await _tap_card(ui, "CardReroll")
	_check(_visible(ui, "ConfirmOverlay"), "a reroll asks first")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	var rolled := normal.get_offer_view()
	_check_eq([int(rolled.get("hand", -1)), int(rolled.get("rerolls", -1))], [1, int(opening["rerolls"]) - 1], "the second hand, one reroll spent")
	_check_eq(_files(dir).size(), 2, "the reroll was saved before it was shown")
	_check(not normal.reroll_offer(opening["token"]), "a repeated reroll (old token) is refused")
	_check(not normal.choose_card(opening["token"], _ids(rolled)[0]), "a choice with the old token is refused")
	_check_eq(_files(dir).size(), 2, "refused commits write nothing")
	var pick: String = _ids(rolled)[0]
	_check(await _claim_via_ui(ui, pick), "claim " + pick + " through the dialog")
	_check(not normal.choose_card(rolled["token"], pick), "the same claim again is refused (no double claim)")
	_check_eq(_files(dir).size(), 3, "one generation per commit")
	_check_has(_text(ui, "MilestoneResult"), "Claimed", "the claim result is shown")
	_check(await _seal_via_ui(ui), "seal March 1250")
	var guard := 0
	while not normal.has_pending_offer() and guard < 8 and not normal.is_terminal():
		guard += 1
		_check(await _seal_via_ui(ui), "seal month %d" % (guard + 1))
	_check(normal.has_pending_offer(), "a milestone card waits after a Seal (default plan, within 9 months)")
	if not normal.has_pending_offer():
		return
	_check(_visible(ui, "CardOverlay") and _disabled(ui, "SealButton"), "the card opens after the Seal; no Seal while it waits")
	var waiting := normal.get_offer_view()
	var files := _files(dir)
	# Leaving and reopening keeps the exact hand and token; no duplicate.
	await _leave(ui)
	await _menu_tap(ui, "Home_normal")
	normal = ui.get_controller()
	_check_eq(_hand(normal.get_offer_view()), _hand(waiting), "the same waiting hand and token after leaving to the menu")
	_check_eq(_files(dir), files, "reopening writes nothing")


## reopen, P18 Normal: the waiting card from the create process, claimed once.
func _reopen_normal(ui) -> void:
	var normal: P18C = ui.get_controller()
	var dir := normal.get_directory()
	_check(not normal.is_region_reveal_pending(), "no reveal after the first Seal")
	_check(normal.has_pending_offer(), "the milestone card is still waiting after a cold reopen")
	if not normal.has_pending_offer():
		return
	_check(int(normal.get_run().months) >= 1 and (normal.get_cards_view()["history"] as Array).size() == 1, "the sealed months and the claimed card are kept")
	var report := JSON.stringify(normal.get_last_outcome().get("record", {}), "", true)
	_check(normal.get_last_outcome().has("record"), "the last Seal's report after a cold reopen")
	var waiting := normal.get_offer_view()
	var token: Dictionary = waiting["token"]
	_check_eq(int(token.get("generation", -1)), normal.get_seal_token(), "the token names the current generation")
	await _tap_node(ui, "NavOverview")
	if not _visible(ui, "CardOverlay") and _visible(ui, "CardOpen"):
		await _tap_node(ui, "CardOpen")
	_check(_visible(ui, "CardOverlay") and _disabled(ui, "SealButton"), "the waiting card opens; no Seal")
	var files := _files(dir)
	var stale := token.duplicate(true)
	stale["generation"] = int(token["generation"]) - 1
	_check(not normal.choose_card(stale, _ids(waiting)[0]), "a stale token is refused")
	_check_eq(_files(dir), files, "a refused claim writes nothing")
	var pick: String = _ids(waiting)[0]
	_check(await _claim_via_ui(ui, pick), "claim " + pick + " after the cold reopen")
	_check(not normal.choose_card(token, pick), "the same claim again is refused (no double claim)")
	_check_eq(_files(dir).size(), files.size() + 1, "exactly one more generation")
	_check_eq(JSON.stringify(normal.get_last_outcome().get("record", {}), "", true), report, "the sealed report is unchanged by the claim")
	# A fresh controller reads the same claim and the Seal's report back.
	var fresh := P18C.new("normal")
	_check(fresh.open(), "a fresh controller opens the slot")
	_check_eq(JSON.stringify(fresh.get_last_outcome().get("record", {}), "", true), report, "the report is read back after the card commit")
	var claimed: Array = fresh.get_cards_view()["history"]
	_check(claimed.size() == 2 and claimed.back()["id"] == pick, "the claimed card is kept once")
	_check_eq(_files(dir).size(), files.size() + 1, "opening writes nothing")


## create, the Charter Year route up to the 50-resident card (claimed).
func _create_charter(ui, charter: P18C) -> void:
	_check(not charter.is_region_reveal_pending(), "prepared checkpoint is beyond region reveal")
	_check_eq(charter.get_charter_view()["open_month"],26,"real prepared start")
	var route := PackedStringArray()
	var chosen := ["granary","field_boundaries","farm","shelterbelts"]
	var index := 0
	var month := 0
	while charter.get_charter_view()["status"] == "active" and month < 15:
		while charter.has_pending_offer():
			var view := charter.get_offer_view()
			if index>=chosen.size():break
			var id: String = chosen[index]
			route.append("%d:%s<%s>" % [int(view["threshold"]), id, ",".join(PackedStringArray(_ids(view)))])
			if not await _claim_via_ui(ui, id):
				_check(false,"route claims "+id)
				return
			index+=1
		if charter.get_charter_view()["status"] != "active":break
		await _tap_node(ui,"NavOverview")
		_check(_visible(ui,"CharterCard"),"goal visible")
		await _tap_node(ui,"GuildSuggestedPlan")
		month += 1
		if not await _seal_via_ui(ui):
			_check(false,"the route seals month %d"%month)
			return
	print("p18 route guild: ", " ".join(route), " -> ", JSON.stringify(charter.get_charter_view()))
	_check_eq(charter.get_charter_view()["status"],"complete","real recognition/tier/hybrid achieved")


## Prints the lines both processes must reproduce exactly.
func _print_slot(slot: String, controller: P18C) -> void:
	print("Saved ", slot, " ", _report(controller).sha256_text())
	var files := _files(controller.get_directory())
	if controller.is_charter():
		for name in _files(controller.get_directory() + "/verified_history"):
			files.append("verified_history/" + name)
	print("p18 files ", slot, ": ", ",".join(PackedStringArray(files)))
	var ids := PackedStringArray()
	for entry in controller.get_cards_view().get("history", []):
		ids.append("%d@%d:%s" % [int(entry["index"]), int(entry["threshold"]), str(entry["id"])])
	print("p18 cards ", slot, ": ", ",".join(ids))
	print("p18 offer ", slot, ": ", _hand(controller.get_offer_view()))
	print("p18 report ", slot, ": ", JSON.stringify(controller.get_last_outcome().get("record", {}), "", true).sha256_text())


## Everything a reopen must reproduce: the slot, its views, the open month's
## forecast (nothing rerolled), the waiting hand and the last Seal's report.
func _report(controller: P18C) -> String:
	var baseline: Variant = controller.get_baseline()
	return JSON.stringify(controller.get_run(), "", true) + JSON.stringify(controller.get_chronicle(), "", true) \
		+ JSON.stringify(controller.get_talents(), "", true) + JSON.stringify(controller.get_profile_view(), "", true) \
		+ JSON.stringify(controller.get_records(), "", true) + JSON.stringify(controller.get_score_view(), "", true) \
		+ JSON.stringify(baseline.to_dict(), "", true) + JSON.stringify(controller.get_market_view(), "", true) \
		+ JSON.stringify(controller.get_treasury_view(), "", true) + JSON.stringify(controller.get_region_view(), "", true) \
		+ JSON.stringify(controller.get_geography_forecast(), "", true) + JSON.stringify(controller.get_cards_view(), "", true) \
		+ JSON.stringify(controller.get_progression(), "", true) + JSON.stringify(controller.get_charter_view(), "", true) \
		+ _hand(controller.get_offer_view()) + JSON.stringify(controller.get_last_outcome().get("record", {}), "", true)


## The offer without its blocker (which follows the session's reveal state).
func _hand(view: Dictionary) -> String:
	var copy := view.duplicate(true)
	copy.erase("blocker")
	return JSON.stringify(copy, "", true)


func _ids(view: Dictionary) -> Array:
	var out := []
	for face in view.get("cards", []):
		out.append(face["id"])
	return out


func _pick(view: Dictionary, prefer: Array) -> String:
	var ids := _ids(view)
	for id in prefer:
		if ids.has(id):
			return str(id)
	return str(ids[0])


func _files(dir: String) -> Array:
	var names := []
	if DirAccess.dir_exists_absolute(dir):
		for name in DirAccess.get_files_at(dir):
			names.append(name)
	names.sort()
	return names


func _menu_tap(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "MenuScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	await _tap_node(ui, node_name)


## Back to the menu; the card dialog (full-screen) is set aside first.
func _leave(ui) -> void:
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "Scenarios")


## Taps a control of the card dialog after scrolling it into view.
func _tap_card(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "CardScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control) and control.is_visible_in_tree():
		scroll.ensure_control_visible(control)
		await _frames(2)
	return await _tap_node(ui, node_name)


## Claims card id of the shown hand through the dialog and its confirmation.
func _claim_via_ui(ui, card_id: String) -> bool:
	var controller: P18C = ui.get_controller()
	var view := controller.get_offer_view()
	var at := _ids(view).find(card_id)
	if at < 0 or not _visible(ui, "CardOverlay"):
		return false
	await _tap_card(ui, "CardChoose_%d" % at)
	_check(_visible(ui, "ConfirmOverlay"), "a claim asks for confirmation")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	var claimed: Array = controller.get_cards_view()["history"]
	return not claimed.is_empty() and claimed.back()["id"] == card_id and int(claimed.back()["index"]) == int(view["index"])


## Real SceneTree round trip: P18 Archive -> P16 Normal (its own scene, save
## and rules) -> Android Back -> P18 Archive.
func _real_round_trip() -> void:
	change_scene_to_file(P18_SCENE)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P18_SCENE, "P18 is the current scene")
	if current_scene == null:
		return
	await _tap_current("Home_archive")
	await _frames(2)
	await _tap_current("Archive_p16")
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P16_SCENE, "P16 Normal opens its own scene")
	if current_scene == null or current_scene.scene_file_path != P16_SCENE:
		return
	var controller = current_scene.get_controller()
	_check(controller != null and controller is P16 and not controller is P18C and controller.get_directory() == "user://towngame/p16/normal",
		"the existing P16 Normal save, directly, under the P16 rules")
	_check(current_scene.find_child("CardOverlay", true, false) == null, "the P16 scene has no cards")
	current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(4)
	_check(current_scene != null and current_scene.scene_file_path == P18_SCENE, "Android Back really returns to P18")
	if current_scene != null and current_scene.scene_file_path == P18_SCENE:
		_check_eq(current_scene.current_view(), "archive", "on the Archive menu")
		current_scene.queue_free()
		await _frames(2)


func _legacy_snapshot() -> Dictionary:
	var snapshot := {}
	for directory in LEGACY:
		if DirAccess.dir_exists_absolute(directory):
			for file in DirAccess.get_files_at(directory):
				snapshot[directory + "/" + file] = FileAccess.get_sha256(directory + "/" + file)
	return snapshot
