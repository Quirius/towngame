extends "res://tests/test_p20_ui_flow.gd"
## Mount the P21 player scene with only the save location, storage, route
## handler and viewport injected; the same paired touch and emulated mouse
## stream as the P4-P20 suites. Checks the P21 scene as the entry point and
## its own root, the menus (Home, one consolidated
## Challenges list with Holy Patronage first and the Proving Ground second,
## an Archive with P20 Normal first), the routes to P20 Normal, the Proving
## Ground and the Ambition Trial (their own scenes, saves and rules) and Back
## to P21; P21 Normal on a fresh profile (no Church card, chip or control
## before a founding; no withdrawal or control switch anywhere); Holy
## Patronage played through the pages (the prepared start, the suggested
## card in the card dialog, the Church faces' tier, institution type,
## trade-off and the irreversible Open Control confirmation, the Church card
## after the founding with its own coin, credibility, subsidy, forecast and
## last month, the suggested subsidy saved as its own commit, the Lord's
## treasury after the subsidy, the report's Church rows, the controlled
## Church and its transition, completion stopping the Seal, nothing real
## earned), Restart from Overview and from the card dialog with the same
## hand, archived attempts, a cold reopen timed; Debug after the completed
## challenge (the compact P21 Church replay first, the P17 cards replay back
## between P16 and P18, every inherited replay kept, both not run until
## tapped, then each run once through the paired stream to its pinned MATCH
## with no save, record, award, profile or controller change); and the Church
## card, the practice card, the card dialog and both Debug replays at the four
## target sizes with safe-area insets. Every displayed number is the
## controller's.
const P21C := preload("res://app/p21_month_controller.gd")
const P21P := preload("res://app/p21_patronage_controller.gd")
const P21F := preload("res://app/p21_patronage_fixture.gd")
const P21Text := preload("res://ui/p21_feedback.gd")
const P21ProfileScript := preload("res://app/p21_profile.gd")
const P21Practice := preload("res://app/p18_practice_store.gd")
const P21CompactDiag := preload("res://app/p21_compact_diagnostic.gd")
const P21P17Replay := preload("res://app/p17_replay_diagnostic.gd")
const P21_SCENE := "res://ui/p21_main.tscn"
## The reviewed pins the two Debug replays must reproduce (their first 8 hex).
const P21_COMPACT_PIN := "5430e223"
const P21_P17_PIN := "825aaa8b"
## Every replay card the P21 Debug page inherits (P4 to P20 but P17).
const P21_INHERITED_REPLAYS := ["ReplayCard", "SeasonReplayCard", "PoliticalReplayCard", "CrisisReplayCard", "PolicyReplayCard", "LegacyReplayCard",
	"ChronicleReplayCard", "P12ReplayCard", "P13ReplayCard", "P14ReplayCard", "P15ReplayCard", "P16ReplayCard", "P18ReplayCard", "P19ReplayCard", "P20ReplayCard"]
const P21_CHALLENGE_IDS := ["holy_patronage", "difficulty_trial", "ambition_trial", "guild_charter", "charter", "geography", "research", "production", "trade",
	"harvest", "legacy", "scoring", "governance", "compound", "crisis", "winter", "heating", "construction"]
const P21_ARCHIVED := ["p20", "p19", "p18", "p17", "p16", "p15", "p14", "p13", "p12", "p11", "p10", "p9", "p8", "p7", "p6", "p5"]


func _run() -> void:
	_suite = "test_p21_ui_flow"
	# Stage C2: the player entry is the P21 scene; P20 and every earlier scene stay in the Archive.
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), P21_SCENE, "the player entry is P21")
	var entry: Node = load(P21_SCENE).instantiate()
	_check(entry.get_script().resource_path == "res://ui/p21_main_ui.gd", "the entry scene runs the P21 UI")
	entry.free()
	for scene in [P20_SCENE, P19_SCENE, P18_SCENE, P17_SCENE, P16_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	_entry_p21()
	await _menus_p21()
	await _routes_p21()
	await _fresh_p21()
	_check(P21F.has_route(), "the Holy Patronage route is chosen (tests/run_p21_patronage_search.gd)")
	if P21F.has_route():
		await _patronage_p21()
		await _layout_p21(BASE, 1.0, Vector4.ZERO)
		await _layout_p21(DESKTOP_16_9, 1.0, Vector4.ZERO)
		await _layout_p21(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
		await _layout_p21(Vector2(960, 600), 1.5, Vector4.ZERO)
	_finish()


func _mounted_scene() -> String:
	return P21_SCENE


func _p21(ui) -> P21C:
	return ui.get_controller() as P21C


func _pat(ui) -> P21P:
	return ui.get_controller() as P21P


func _mount_routed_p21(scene_path: String, key: String, view: String, dir: String):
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
	LegacyRoute.offer(self, scene_path, key, P21_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


# --- Entry and menus -----------------------------------------------------------------------

func _entry_p21() -> void:
	var ui = load(P21_SCENE).instantiate()
	_check_eq(ui.save_root, P21C.P21_ROOT, "the P21 scene saves under its own root")
	var p20 = load(P20_SCENE).instantiate()
	_check_eq(p20.save_root, P20C.P20_ROOT, "the archived P20 scene keeps its root")
	ui.free()
	p20.free()


func _menus_p21() -> void:
	var dir := _fresh_dir("p21_menus")
	var ui = await _launch_p11(dir)
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P21 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P21_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles.slice(0, 3), ["Holy Patronage", "Proving Ground", "Ambition Trial"], "one consolidated list, Holy Patronage first")
	_check_eq(_node(ui, "ChallengeGrid").get_child_count(), P21_CHALLENGE_IDS.size(), "every earlier challenge still listed once")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	for id in P21_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
	_check_eq(_text(ui, "Archive_p20"), "Difficulty Normal", "P20 Normal is the first archived settlement")
	_check_eq(_text(ui, "Archive_p19"), "Ambitions Normal", "then P19 Normal")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq(_text(ui, "LegacyBalance"), "0 LP", "the P21 profile starts fresh")
	_check(_visible(ui, "LegacyAchievementsCard"), "the Legacy Achievements")
	await _unmount(ui)


func _routes_p21() -> void:
	var dir := _fresh_dir("p21_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p20", P20_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_difficulty_trial", P20_SCENE, "difficulty_trial", "challenges"],
		["Home_archive", "Archive_p19", P19_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_ambition_trial", P19_SCENE, "ambition_trial", "challenges"],
		["Home_challenges", "Challenge_guild_charter", P18_SCENE, "guild_charter", "challenges"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P21_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	var written := 0
	for sub in ["normal", "holy_patronage", "profile", "records"]:
		written += _sub_files(dir, sub)
	_check_eq(written, 0, "leaving for an earlier scene writes nothing here")
	await _unmount(ui)
	# P20 Normal opens directly in the P20 scene, saves and rules; Back returns to P21.
	var save := _fresh_dir("p21_route_p20")
	var old = await _mount_routed_p21(P20_SCENE, "normal", "archive", save)
	var controller = old.get_controller()
	_check(controller != null and controller is P20C and not controller is P21C, "P20 Normal opens under the P20 rules")
	if controller != null:
		_check_eq(controller.get_directory(), save + "/normal", "its own unchanged save")
		_check(_node(old, "ChurchCard") == null and _node(old, "PatronageCard") == null, "the P20 scene has no Church")
		var before := _routes.size()
		await _tap_node(old, "Scenarios")
		_check_eq(_routes.size(), before + 1, "Back from P20 Normal returns to the P21 menu")
		if _routes.size() == before + 1:
			_check_eq([_routes.back()[0], _routes.back()[1].view], [P21_SCENE, "archive"], "to the archive")
	await _unmount(old)
	# The Proving Ground stays playable in the P20 scene.
	var trial_save := _fresh_dir("p21_route_trial")
	var trial = await _mount_routed_p21(P20_SCENE, "difficulty_trial", "challenges", trial_save)
	var tc = trial.get_controller()
	_check(tc != null and tc is P20C and not tc is P21C and tc.is_trial(), "the Proving Ground opens under the P20 rules")
	await _unmount(trial)


# --- P21 Normal: nothing of the Church before a founding ---------------------------------------

func _fresh_p21() -> void:
	var dir := _fresh_dir("p21_fresh")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p21(ui)
	_check(controller != null and controller.get_p21_key() == "normal" and not controller.is_practice() and not controller is P21P, "P21 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot under the P21 save root")
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "RegionBegin")
	_check(await _claim_via_ui(ui, _ids(controller.get_offer_view())[0]), "claim the opening card")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check(not controller.has_church() and not _visible(ui, "ChurchCard") and not _own(ui, "ChurchPoliticsChip"), "no Church card or chip before a founding")
	_check(not _visible(ui, "PatronageCard"), "no practice card in Normal")
	for name in ["ChurchWithdraw", "ChurchControl", "ChurchControlToggle", "ChurchCooldown", "Faith", "ChurchPriest"]:
		_check(_node(ui, name) == null, "no %s control anywhere" % name)
	_check(await _seal_via_ui(ui), "seal March 1250")
	_check_has(_text(ui, "TreasuryChipText"), "Coin", "the treasury chip as before")
	_check(not _text(ui, "TreasuryChipText").contains("Church"), "no Church subsidy without a Church")
	await _unmount(ui)


# --- Holy Patronage through the pages -------------------------------------------------------------

func _open_patronage(ui) -> P21P:
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_holy_patronage")
	return _pat(ui)


## Claims the route's pending cards through the dialog; checks the Church faces.
func _claim_route_via_ui(ui, controller: P21P, faces_seen: Dictionary) -> bool:
	var guard := 0
	while controller.has_pending_offer() and guard < P21F.ROUTE_INDEX_MAX:
		guard += 1
		if not _visible(ui, "CardOverlay"):
			await _tap_node(ui, "NavOverview")
			if _visible(ui, "CardOpen"):
				await _tap_node(ui, "CardOpen")
		var view := controller.get_patronage_view()
		var next: Dictionary = view.get("next", {})
		_check(bool(view["on_route"]) and bool(next.get("in_hand", false)), "the route's card is in the hand")
		_check(_visible(ui, "CardRestart") and _visible(ui, "CardGuide"), "the card dialog offers Restart challenge and names the route card")
		_check_has(_text(ui, "CardGuide"), str(next.get("label", "?")), "the dialog names the suggested card")
		var offer := controller.get_offer_view()
		var faces: Array = offer["cards"]
		for i in faces.size():
			if not bool(faces[i]["church"]):
				continue
			var id := str(faces[i]["id"])
			faces_seen[id] = true
			_check_eq(_text(ui, "CardTier_%d" % i), P21Text.face_tier(faces[i]), "%s: tier and type on the face" % id)
			_check_has(_text(ui, "CardText_%d" % i), "Trade-off", "%s: the political trade-off on the face" % id)
			_check_has(_text(ui, "CardType_%d" % i), "Institution", "%s: an institution, no building" % id)
			if id == "open_control":
				_check_has(_text(ui, "CardTier_%d" % i), "rare · irreversible", "Open Control is marked rare and irreversible")
				_check_eq(_text(ui, "CardChoose_%d" % i), "Take control", "its button names the act")
		var card := str(next.get("card", ""))
		if card == "open_control":
			var at := _ids(offer).find(card)
			await _tap_card(ui, "CardChoose_%d" % at)
			_check_has(_text(ui, "ConfirmLabel"), "cannot be undone", "the Open Control confirmation says it is irreversible")
			_check_has(_text(ui, "ConfirmLabel"), "never", "no card, month or reload returns it")
			await _tap_node(ui, "ConfirmCancel")
			await _frames(2)
			_check(not controller.has_church() or not controller.get_church_view()["irreversible"], "cancelling claims nothing")
		if not await _claim_via_ui(ui, card):
			_check(false, "claim %s through the dialog" % card)
			return false
	return true


func _patronage_p21() -> void:
	var dir := _fresh_dir("p21_patronage")
	var ui = await _launch_p11(dir)
	var t := Time.get_ticks_msec()
	var controller: P21P = await _open_patronage(ui)
	var open_ms := Time.get_ticks_msec() - t
	_check(controller != null and controller.is_practice() and controller.is_patronage(), "Holy Patronage opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	print("test_p21_ui_flow Holy Patronage first open ms=%d %s" % [open_ms, JSON.stringify(controller.get_patronage_stats())])
	controller.set_view_check(true)
	_check_eq(controller.get_directory(), dir + "/holy_patronage", "separate practice slot")
	_check_eq(int(controller.get_run()["serial"]), P21F.SERIAL, "the fixed run")
	_check(not _visible(ui, "DifficultyOverlay") and not _visible(ui, "AmbitionOverlay") and not controller.is_region_reveal_pending(), "no founding screens: the run is prepared")
	_check(_visible(ui, "CardOverlay"), "the pending milestone opens the card dialog")
	var first := _ids(controller.get_offer_view())
	# Restart from the card dialog: the same hand, the older attempt archived.
	var archived := _sub_files(dir + "/holy_patronage", P21Practice.ARCHIVE) + _sub_files(dir, "holy_patronage")
	_check(await _tap_card(ui, "CardRestart"), "Restart from the card dialog")
	_check_has(_text(ui, "ConfirmLabel"), "Restart the Holy Patronage", "the restart asks first")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq(_ids(controller.get_offer_view()), first, "the same hand after the restart")
	_check(_sub_files(dir + "/holy_patronage", P21Practice.ARCHIVE) + _sub_files(dir, "holy_patronage") > archived, "the older attempt is kept, not deleted")
	# The guided route through the pages.
	var faces_seen := {}
	var seals := 0
	var report_checked := false
	var charity_seen := false
	var treasury_checked := false
	while str(controller.get_patronage_view()["status"]) == "active" and seals < P21F.GUIDED_SEALS_MAX:
		if not await _claim_route_via_ui(ui, controller, faces_seen):
			break
		if _visible(ui, "CardOverlay"):
			await _tap_card(ui, "CardInspect")
		await _tap_node(ui, "NavOverview")
		var view := controller.get_patronage_view()
		if str(view["status"]) != "active":
			break
		_check_eq(_text(ui, "PatronageProgress"), P21Text.short(view), "live practice progress")
		_check_eq(_text(ui, "PatronageObjectives"), P21Text.objectives(view), "the five steps")
		if controller.has_church():
			var church := controller.get_church_view()
			_check(_visible(ui, "ChurchCard"), "the Church card once founded")
			_check_eq([_text(ui, "ChurchTitle"), _text(ui, "ChurchCredibilityChipText"), _text(ui, "ChurchTreasuryChipText")],
				[P21Text.title(church), P21Text.credibility_chip(church), P21Text.treasury_chip(church)], "status, credibility and the Church's own coin")
			_check_eq(_text(ui, "ChurchForecast"), P21Text.forecast_line(church), "the forecast tithe, subsidy and support")
			var subsidy: Dictionary = view["subsidy"]
			if int(subsidy["current"]) != int(subsidy["suggested"]) and str(subsidy["blocker"]).is_empty():
				var files := _sub_files(dir, "holy_patronage") + _sub_files(dir + "/holy_patronage", P21Practice.ARCHIVE)
				_check(not _disabled(ui, "PatronageSubsidy"), "the suggested subsidy can be set")
				await _tap_node(ui, "PatronageSubsidy")
				await _frames(2)
				_check_eq(int(controller.get_church_view()["subsidy"]), P21F.SUGGESTED_SUBSIDY, "the suggested subsidy is saved")
				_check_has(_text(ui, "ChurchSubsidyNote"), "Subsidy saved", "shown once saved")
				_check_eq(_sub_files(dir, "holy_patronage") + _sub_files(dir + "/holy_patronage", P21Practice.ARCHIVE), files + 1, "its own generation")
			var f: Dictionary = controller.get_church_view()["forecast"]
			if not treasury_checked and not f.is_empty() and int(f["subsidy"]) > 0:
				treasury_checked = true
				_check_has(_text(ui, "TreasuryChipText"), "to the Church", "the Lord's treasury chip after the subsidy")
				_check_has(_text(ui, "TreasuryLine"), "after the %d Coin Church subsidy" % int(f["subsidy"]), "the closing after the subsidy")
		_check(not _disabled(ui, "PatronageSuggestedPlan"), "the suggested plan before each Seal")
		await _tap_node(ui, "PatronageSuggestedPlan")
		if not await _seal_via_ui(ui):
			_check(false, "Holy Patronage Seal %d" % (seals + 1))
			break
		seals += 1
		var report: Dictionary = controller.get_last_outcome().get("church", {})
		if int(report.get("charity", 0)) > 0:
			charity_seen = true
		if not report.is_empty() and (not report_checked or int(report.get("charity", 0)) > 0):
			report_checked = true
			if _visible(ui, "CardOverlay"):
				await _tap_card(ui, "CardReport")
			elif _visible(ui, "LastMonth"):
				await _tap_node(ui, "LastMonth")
			if _visible(ui, "ReportOverlay"):
				for row in P21Text.report_rows(report):
					_check_eq(_text(ui, "ReportChurchRow_%s_text" % row[0]), row[3], "the report's Church row " + str(row[0]))
				if int(report["charity"]) > 0:
					_check_has(_text(ui, "ReportChurchRow_church_charity_text"), "not goods", "charity is named as political relief")
				await _tap_node(ui, "ReportClose")
	var final := controller.get_patronage_view()
	print("test_p21_ui_flow Holy Patronage route: seals=%d -> %s" % [seals, JSON.stringify(final)])
	_check_eq(final["status"], "complete", "Holy Patronage completes through the pages")
	_check(faces_seen.has("church") and faces_seen.has("open_control"), "both Church faces were shown")
	_check(charity_seen and report_checked, "a charity month and the report's Church rows")
	_check(treasury_checked, "the treasury after the subsidy was shown")
	_check(_disabled(ui, "SealButton"), "no Seal after completion")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check_eq(_text(ui, "PatronageEnd"), P21Text.end_line(final), "the practice says it is complete")
	_check_eq(_text(ui, "ChurchTitle"), "Openly controlled Church", "the controlled Church")
	_check(controller.get_award().is_empty() and controller.get_award_preview() == -1, "no Legacy Points")
	for sub in ["normal", "records", "profile", P21P.PATRONAGE_RECORD_DIR, P21P.PATRONAGE_PROFILE_DIR]:
		_check_eq(_sub_files(dir, sub), 0, "practice writes nothing in " + sub)
	_check_eq(controller.get_view_stats()["mutated"], 0, "the practice pages never mutate shared view copies")
	# The reported case: the challenge passed, then Debug's replays.
	await _debug_replays_p21(ui, controller, dir)
	await _tap_node(ui, "NavOverview")
	# Restart from Overview, then a cold reopen through the menu.
	await _tap_node(ui, "PatronageRestart")
	_check_has(_text(ui, "ConfirmLabel"), "Restart the Holy Patronage", "the Overview restart asks first")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq([controller.get_patronage_view()["status"], _ids(controller.get_offer_view())], ["active", first], "a fresh attempt with the same hand")
	await _unmount(ui)
	t = Time.get_ticks_msec()
	ui = await _launch_p11(dir)
	controller = await _open_patronage(ui)
	var reopen := Time.get_ticks_msec() - t
	print("test_p21_ui_flow Holy Patronage timing menu_cold_reopen_ms=%d" % reopen)
	_check(controller != null and _ids(controller.get_offer_view()) == first and _visible(ui, "CardOverlay"), "the pending card after a cold reopen")
	var real := P21ProfileScript.new(dir + "/profile", "normal")
	_check(real.reload() and real.balance() == 0, "the real P21 profile is untouched by practice")
	await _unmount(ui)


# --- Debug replays -----------------------------------------------------------------------------------

## Every file under dir (relative path -> SHA-256): a write, overwrite or
## delete anywhere changes it.
func _p21_files(dir: String, rel: String = "") -> Dictionary:
	var out := {}
	var at := dir + rel
	if not DirAccess.dir_exists_absolute(at):
		return out
	for file in DirAccess.get_files_at(at):
		out[rel + "/" + file] = FileAccess.get_sha256(at + "/" + file)
	for sub in DirAccess.get_directories_at(at):
		out.merge(_p21_files(dir, rel + "/" + sub))
	return out


func _p21_state(controller: P21P) -> String:
	return JSON.stringify([controller.get_patronage_view(), controller.get_church_view(), controller.get_run(), controller.get_seal_token(),
		controller.get_phase(), controller.get_award(), controller.get_award_preview(), controller.get_last_outcome()], "", true)


## Taps one Debug replay through the paired touch and mouse stream and waits
## for its result (getter: the UI's result accessor).
func _run_debug_replay(ui, button: String, getter: String) -> Dictionary:
	_check(not _disabled(ui, button), button + " is enabled before the tap")
	_check(await _tap_node(ui, button), button + " tapped")
	var result: Dictionary = {}
	for _i in 20:
		result = ui.call(getter)
		if not result.is_empty():
			break
		await _frames(1)
	return result


## Debug in the P21 scene: the compact P21 Church replay first and the P17
## cards replay between P16 and P18, every inherited replay kept; both not
## run until tapped, then each run once to its pinned MATCH, enabled again,
## and nothing saved or changed.
func _debug_replays_p21(ui, controller: P21P, dir: String) -> void:
	_check(await _tap_node(ui, "NavDebug"), "Debug opens after the challenge")
	await _frames(2)
	_check(_visible(ui, "DebugPage"), "the Debug page is shown")
	for card in ["P21ReplayCard", "P17ReplayCard", "P21ReplayRun", "P17ReplayRun", "P21ReplayStatus", "P17ReplayStatus"]:
		_check(_visible(ui, card), "Debug offers " + card)
	for card in P21_INHERITED_REPLAYS:
		_check(_visible(ui, card), "Debug keeps " + card)
	var newest := _node(ui, "P21ReplayCard") as Control
	var older := _node(ui, "P17ReplayCard") as Control
	var p16 := _node(ui, "P16ReplayCard") as Control
	var p18 := _node(ui, "P18ReplayCard") as Control
	_check(newest != null and newest.get_index() == 0, "the P21 replay is first on Debug, before the older diagnostics")
	_check(older != null and p16 != null and p18 != null and older.get_parent() == p18.get_parent() and p16.get_index() < older.get_index() \
		and older.get_index() < p18.get_index(), "the P17 replay stands between the P16 and P18 replays")
	_check_eq([_text(ui, "P21ReplayRun"), _text(ui, "P17ReplayRun")], ["Run P21 church replay", "Run P17 cards replay"], "clear replay button labels")
	_check_eq([_text(ui, "P21ReplayStatus"), _text(ui, "P17ReplayStatus")], ["P21 church replay: not run", "P17 cards replay: not run"], "neither replay runs until asked")
	_check_eq([_text(ui, "P20ReplayStatus"), _text(ui, "P19ReplayStatus"), _text(ui, "P18ReplayStatus")],
		["P20 difficulty replay: not run", "P19 ambitions replay: not run", "P18 cards replay: not run"], "the inherited replays are not run either")
	_check(ui.get_p21_replay_result().is_empty() and ui.get_p17_replay_result().is_empty(), "nothing ran when the scene or Debug opened")
	var balance := P21ProfileScript.new(dir + "/profile", "normal")
	var lp := balance.balance() if balance.reload() else -1
	var files := _p21_files(dir)
	var state := _p21_state(controller)
	# The compact P21 Church replay.
	var church := await _run_debug_replay(ui, "P21ReplayRun", "get_p21_replay_result")
	_check(not church.is_empty(), "the P21 replay ran once when tapped")
	if not church.is_empty():
		_check_eq(_text(ui, "P21ReplayStatus"), P21CompactDiag.format_status(church), "the P21 status line is the replay's own")
		_check(church.ok and church.complete and church.agree and church.pinned and church.route, "the P21 replay agrees, keeps the route and its pin: " + _text(ui, "P21ReplayStatus"))
		_check(P21CompactDiag.PINNED_SHA256.begins_with(P21_COMPACT_PIN) and str(church.sha256) == P21CompactDiag.PINNED_SHA256, "the exact pinned P21 digest")
		_check_eq(_text(ui, "P21ReplayStatus"), "P21 church replay: MATCH (%s)" % P21_COMPACT_PIN, "the P21 replay shows MATCH " + P21_COMPACT_PIN)
	_check(not _disabled(ui, "P21ReplayRun"), "the P21 replay button is enabled again")
	_check_eq(_text(ui, "P17ReplayStatus"), "P17 cards replay: not run", "the P17 replay still waits for its own tap")
	# The P17 cards replay.
	var cards := await _run_debug_replay(ui, "P17ReplayRun", "get_p17_replay_result")
	_check(not cards.is_empty(), "the P17 replay ran once when tapped")
	if not cards.is_empty():
		_check_eq(_text(ui, "P17ReplayStatus"), P21P17Replay.format_status(cards), "the P17 status line is the replay's own")
		_check(cards.ok and cards.complete and cards.agree and cards.pinned, "the P17 replay agrees with its pin: " + _text(ui, "P17ReplayStatus"))
		_check(P21P17Replay.PINNED_SHA256.begins_with(P21_P17_PIN) and str(cards.sha256) == P21P17Replay.PINNED_SHA256, "the exact pinned P17 digest")
		_check_eq(_text(ui, "P17ReplayStatus"), "P17 cards replay: MATCH (%s)" % P21_P17_PIN, "the P17 replay shows MATCH " + P21_P17_PIN)
	_check(not _disabled(ui, "P17ReplayRun"), "the P17 replay button is enabled again")
	_check_eq(_text(ui, "P21ReplayStatus"), P21CompactDiag.format_status(church) if not church.is_empty() else "", "the P21 status is kept")
	_check_eq(_p21_files(dir), files, "the replays write, change or delete no save, record, award or profile file")
	_check_eq(_p21_state(controller), state, "the challenge's controller state is untouched")
	var after := P21ProfileScript.new(dir + "/profile", "normal")
	_check_eq(after.balance() if after.reload() else -1, lp, "the real P21 profile is unchanged")
	_check(controller.get_award().is_empty() and controller.get_award_preview() == -1, "still no Legacy Points")


# --- Layout -----------------------------------------------------------------------------------------

func _reachable(ui, page: ScrollContainer, safe: Rect2, scale: float, label: String, target: String) -> void:
	var control := _node(ui, target) as Control
	_check(control != null and control.is_visible_in_tree(), "%s: %s shown" % [label, target])
	if control == null or page == null:
		return
	if page.is_ancestor_of(control):
		page.ensure_control_visible(control)
		await _frames(2)
	var rect := control.get_global_rect()
	_check(safe.encloses(rect) and rect.size.y >= 44.0 * scale - 1.0, "%s: %s is a reachable touch target (%s)" % [label, target, rect])


## The Holy Patronage card dialog, the Church card and the practice card at
## a target size: inside the safe area, never wider than the page, the
## controls reachable touch targets; after one Seal every page fits and
## every tab is reachable.
func _layout_p21(view: Vector2, scale: float, insets: Vector4) -> void:
	var label := "%dx%d x%s" % [int(view.x), int(view.y), str(scale)]
	var dir := _fresh_dir("p21_layout")
	var ui = await _launch_p11(dir, view, scale, insets)
	var controller: P21P = await _open_patronage(ui)
	if controller == null:
		_check(false, label + ": Holy Patronage opens")
		await _unmount(ui)
		return
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	_check(_visible(ui, "CardOverlay"), label + ": the card dialog")
	var dialog := _node(ui, "CardDialog") as Control
	_check(dialog != null and safe.encloses(dialog.get_global_rect()), label + ": the card dialog inside the safe area")
	for target in ["CardRestart", "CardInspect"]:
		var control := _node(ui, target) as Control
		_check(control != null and control.is_visible_in_tree() and safe.encloses(control.get_global_rect()), "%s: %s reachable" % [label, target])
	var guard := 0
	while not controller.has_church() and controller.has_pending_offer() and guard < P21F.ROUTE_INDEX_MAX:
		guard += 1
		var card := str(controller.get_patronage_view()["next"].get("card", ""))
		var offer := controller.get_offer_view()
		var at := _ids(offer).find(card)
		if at < 0:
			break
		if card == "church":
			var face := _node(ui, "CardFace_%d" % at) as Control
			var scroll := _node(ui, "CardScroll") as ScrollContainer
			_check(face != null and scroll != null and face.get_combined_minimum_size().x <= scroll.size.x + 1, label + ": the Church face fits the dialog")
		if not await _claim_via_ui(ui, card):
			_check(false, "%s: claim %s" % [label, card])
			break
	_check(controller.has_church(), label + ": the Church is founded")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	var page := _node(ui, "Scroll") as ScrollContainer
	for card_name in ["ChurchCard", "PatronageCard"]:
		var card := _node(ui, card_name) as Control
		_check(page != null and card != null and card.is_visible_in_tree() and card.get_combined_minimum_size().x <= page.size.x + 1, "%s: %s fits the page" % [label, card_name])
	for target in ["PatronageRestart", "PatronageSuggestedPlan", "PatronageSubsidy", "ChurchSubsidyLess", "ChurchSubsidyMore", "ChurchSubsidySet"]:
		await _reachable(ui, page, safe, scale, label, target)
	await _tap_node(ui, "ChurchSubsidyMore")
	await _frames(2)
	_check_has(_text(ui, "ChurchSubsidyValue"), "Subsidy 1", label + ": the draft subsidy steps without saving")
	_check_eq(int(controller.get_church_view()["subsidy"]), 0, label + ": nothing saved by a step")
	# One Seal, then the pages: never wider than their scroller, and the
	# seven tabs whole inside the safe area at once as touch targets (tapped
	# where they are drawn; Debug is checked, not opened).
	await _tap_node(ui, "PatronageSuggestedPlan")
	_check(await _seal_via_ui(ui), label + ": one Seal")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	var tabs := ["NavOverview", "NavPeople", "NavProjects", "NavEconomy", "NavGovernance", "NavChronicle", "NavDebug"]
	for tab in tabs.slice(0, 6):
		await _tap_node(ui, tab)
		await _frames(2)
		var pages := _node(ui, "Pages") as Control
		page = _node(ui, "Scroll") as ScrollContainer
		_check(pages != null and page != null and pages.get_combined_minimum_size().x <= page.size.x + 1,
			"%s: %s never wider than its scroller (%s in %s)" % [label, tab, pages.get_combined_minimum_size() if pages != null else Vector2.ZERO, page.size if page != null else Vector2.ZERO])
		for nav in tabs:
			var button := _node(ui, nav) as Control
			var rect := button.get_global_rect() if button != null else Rect2()
			_check(button != null and button.is_visible_in_tree() and safe.encloses(rect) and rect.size.y >= 46.0 * scale - 1.0 and rect.size.x >= 44.0 * scale - 1.0,
				"%s on %s: %s a reachable tab (%s)" % [label, tab, nav, rect])
	await _unmount(ui)
