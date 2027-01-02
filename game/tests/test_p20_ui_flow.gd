extends "res://tests/test_p19_ui_flow.gd"
## Mount the configured P20 player scene with only the save location,
## storage, route handler and viewport injected; the same paired touch and
## emulated mouse stream as the P4-P19 suites. Checks the P20 entry (the real
## P20 root, never an earlier one), the menus (Normal, Legacy with the
## achievements and requirements, one consolidated Challenges list with the
## Proving Ground first and the Ambition Trial second, an Archive with P19
## Normal first), the routes to P19 Normal and the Ambition Trial (the P19
## scene, saves and rules, unchanged) and Back to P20; P20 Normal on a fresh
## profile (both gates closed: no difficulty and no Ambition screen, the
## region and cards as before), with the Ambitions open (no difficulty, the
## Ambition after the region) and with both open (the difficulty dialog
## first: no region, Ambition, card or Seal before it; no bypass; Back,
## Android Back, a pause and a cold reopen keep the same choice and token;
## the confirmation; saved before shown; irrevocable; then the region, the
## Ambition and the cards; Hard on Overview, World Pressure, politics, the
## report and the Chronicle; Debug's compact P20 replay, not run until
## pressed, then run once without a save); a failed difficulty write retried and
## discarded; an ended run's award (base and final score, the score LP and
## the fixed Ambition reward, the achievement it opened) shown once and the
## same after a cold reopen; an ended Hard run (x1.5 once on the run total,
## never per month); the Proving Ground played through the pages (Normal
## fails, Restart from Overview and the card dialog with the same hands, the
## tuned Hard route to completion, No Ambition fails, nothing real earned,
## restarts archived and timed, a cold reopen timed); and the difficulty
## dialog's layout at the target sizes with safe-area insets. Every
## displayed number is the controller's.
const P20C := preload("res://app/p20_month_controller.gd")
const P20Text := preload("res://ui/p20_feedback.gd")
const P20ProfileScript := preload("res://app/p20_profile.gd")
const P20Book := preload("res://app/p20_record_book.gd")
const P20D := preload("res://domain/p20_difficulty.gd")
const P20Slot := preload("res://domain/p20_state.gd")
const P20M := preload("res://domain/p20_month.gd")
const P20Codec := preload("res://persistence/p20_generation_codec.gd")
const P20Score := preload("res://domain/p12_score.gd")
const P20FaultIO := preload("res://tests/fault_storage_io.gd")
const P20Practice := preload("res://app/p18_practice_store.gd")
const P20Compact := preload("res://app/p20_compact_diagnostic.gd")
const P20_SCENE := "res://ui/p20_main.tscn"
const P20_CHALLENGE_IDS := ["difficulty_trial", "ambition_trial", "guild_charter", "charter", "geography", "research", "production", "trade", "harvest", "legacy",
	"scoring", "governance", "compound", "crisis", "winter", "heating", "construction"]
const P20_ARCHIVED := ["p19", "p18", "p17", "p16", "p15", "p14", "p13", "p12", "p11", "p10", "p9", "p8", "p7", "p6", "p5"]
## The genuine Proving Ground route (tests/test_p20_controller.gd, verified
## in Stage A): 10 Seals with these cards, Hard and Thriving population I.
const P20_ROUTE_SEALS := 10
const P20_ROUTE_CARDS := "logging_camp,farm,logging_camp,rubble_footings"


func _run() -> void:
	_suite = "test_p20_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p21_main.tscn", "player entry is P21; P20 retained and mounted directly")
	_check(ResourceLoader.exists(P20_SCENE), "the P20 scene retained: " + P20_SCENE)
	for scene in [P19_SCENE, P18_SCENE, P17_SCENE, P16_SCENE, P15_SCENE, P14_SCENE, P13_SCENE, P12_SCENE, P11_SCENE, P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	_entry_p20()
	await _menus_p20()
	await _routes_p20()
	await _fresh_p20()
	await _one_gate_p20()
	await _both_p20()
	await _fault_p20()
	await _reward_p20()
	await _hard_end_p20()
	await _trial_p20()
	await _layout_p20(BASE, 1.0, Vector4.ZERO)
	await _layout_p20(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p20(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout_p20(Vector2(960, 600), 1.5, Vector4.ZERO)
	_finish()


func _mounted_scene() -> String:
	return P20_SCENE


func _p20(ui) -> P20C:
	return ui.get_controller() as P20C


func _p20_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "difficulty_trial", "profile", "records", "trial_profile", "trial_records"]:
		count += _sub_files(dir, sub)
	return count


## The node's own visibility flag (it may sit on a hidden tab).
func _own(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	return control != null and control.visible


func _difficulty_json(view: Dictionary) -> String:
	var copy := view.duplicate(true)
	copy.erase("blocker")
	return JSON.stringify(copy, "", true)


## A settled record of a run (tests/test_p20_controller.gd; its score at its
## difficulty).
func _p20_record(serial: int, base: int, level: String = "normal", ambition: String = "none", tier: int = 0) -> Dictionary:
	var start := 1250 * 12 + 2
	return {"ambition": ambition, "ambition_complete": ambition != "none", "ambition_month": 3 if ambition != "none" else 0, "ambition_tier": tier,
		"base_score": base, "best_index": start, "best_points": mini(base, 50), "completed": 0, "crises": 0, "difficulty": level, "end_index": start + 9,
		"final_generation": 21, "final_population": 50, "id": "normal_run_%06d" % serial, "months": 10, "peak_development": 0, "peak_population": 60,
		"policy_changes": 0, "reason": "overthrown", "rules": P20Score.RULES_ID, "score": P20D.final_score(level, base), "serial": serial,
		"shortage_months": 0, "slot": "normal", "start_index": start, "started_generation": 0, "survived": 9}


## Settled records in dir (their awards are earned from them on the next
## open unless awards is true).
func _p20_seed(dir: String, records: Array, awards: bool = false) -> void:
	var book := P20Book.new(dir + "/records")
	for r in records:
		_check_eq(book.append(r), P20Book.Append.ADDED, "seed record %s" % r["id"])
	if awards:
		var profile := P20ProfileScript.new(dir + "/profile", "normal")
		for r in records:
			_check_eq(profile.claim(r), P20ProfileScript.Result.ADDED, "seed award %s" % r["id"])


## Run 1 earns 5 LP from its score (Ambitions); run 2 completes Thriving
## population I (Hard).
func _p20_seed_both(dir: String, awards: bool = false) -> void:
	_p20_seed(dir, [_p20_record(1, 500), _p20_record(2, 200, "normal", "thriving", 1)], awards)


## A genuine overthrown P20 run of serial founded with gates at level with
## family tier (or "none"): the Guild warm-up cards (then preferred ones) and
## the suggested plan until the Ambition is complete (or grow months), then
## forced unrest until an overthrow. [state, outcome of the last Seal,
## completed] or [].
func _p20_terminal(serial: int, gates: Dictionary, level: String, family: String, tier: int, unlocked: Dictionary, grow: int) -> Array:
	var slot: Variant = P20Slot.open_p20(0, serial, P19Legacy.empty_ranks(), P19Prog.empty_ranks(), unlocked, gates)
	if slot == null:
		return []
	if slot.difficulty_pending():
		var d: Variant = P20M.select_difficulty(slot, P20M.difficulty_event(P20M.difficulty_token(slot), level))
		if not d.is_ok():
			return []
		slot = d.get_state()
	if slot.ambition_pending():
		var token := P20M.ambition_token(slot)
		var a: Variant = P20M.select_ambition(slot, P20M.decline_event(token) if family == "none" else P20M.choose_ambition_event(token, family, tier))
		if not a.is_ok():
			return []
		slot = a.get_state()
	var outcome := {}
	for phase in ["grow", "fall"]:
		for month in 60:
			while not P20M.offer_view(slot).is_empty():
				var v := P20M.offer_view(slot)
				var index: int = (slot.cards["history"] as Array).size()
				slot = P20M.choose(slot, v["token"], _p19_pick(v, P19Guild.WARMUP[index] if index < P19Guild.WARMUP.size() else "")).get_state()
			if phase == "grow" and (int(slot.ambition_progress()["complete_month"]) > 0 if family != "none" else month >= grow):
				break
			var base: Variant = slot.duplicate_state()
			if phase == "fall":
				base.political = {"legitimacy": 0, "unrest": 100}
			var step: Variant = P20M.resolve(base, P19Guild.suggested_plan(base).freeze())
			if not step.is_ok():
				return []
			slot = step.get_state()
			outcome = step.get_outcome()
			if slot.is_finished():
				return [slot, outcome, int(slot.ambition_progress()["complete_month"]) > 0]
	return []


func _p20_write(dir: String, state: Variant, outcome: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var write: Variant = P19Store.new(dir, null, P20Codec.new("normal")).write_generation(state, outcome)
	return write.status == P19WriteResult.Status.COMMITTED


func _mount_routed_p20(scene_path: String, key: String, view: String, dir: String):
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
	LegacyRoute.offer(self, scene_path, key, P20_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


## Chooses level through the difficulty dialog and its confirmation.
func _choose_difficulty_via_ui(ui, level: String) -> bool:
	if not _visible(ui, "DifficultyOverlay"):
		return false
	await _tap_difficulty(ui, "DifficultyChoose_" + level)
	_check(_visible(ui, "ConfirmOverlay"), "a difficulty asks for confirmation")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	var view := _p20(ui).get_difficulty_view()
	return str(view.get("level", "")) == level and not bool(view.get("pending", true))


## Taps a control of the difficulty dialog after scrolling it into view.
func _tap_difficulty(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "DifficultyScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control) and control.is_visible_in_tree():
		scroll.ensure_control_visible(control)
		await _frames(2)
	return await _tap_node(ui, node_name)


# --- Entry and menus -----------------------------------------------------------------------

## The P20 scene's own root; never an earlier one.
func _entry_p20() -> void:
	var ui = load(P20_SCENE).instantiate()
	_check_eq(ui.save_root, P20C.P20_ROOT, "the P20 scene saves under its own root")
	_check(ui.save_root != P19C.P19_ROOT, "never the P19 root")
	var p19 = load(P19_SCENE).instantiate()
	_check_eq(p19.save_root, P19C.P19_ROOT, "the archived P19 scene keeps its root")
	ui.free()
	p19.free()
	for earlier in [P19C.P19_ROOT, "user://towngame/p18", "user://towngame/p17"]:
		var c := P20C.new("normal", earlier)
		_check(not c.open(), "a P20 slot never opens under the earlier root " + earlier)


func _menus_p20() -> void:
	var dir := _fresh_dir("p20_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P20 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P20_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles.slice(0, 4), ["Proving Ground", "Ambition Trial", "Guild Charter", "Charter Year"], "one consolidated list, the Proving Ground first")
	_check_eq(_node(ui, "ChallengeGrid").get_child_count(), P20_CHALLENGE_IDS.size(), "every earlier challenge still listed once")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	for id in P20_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
	_check_eq(_text(ui, "Archive_p19"), "Ambitions Normal", "P19 Normal is the first archived settlement")
	_check_eq(_text(ui, "Archive_p18"), "Specialization Normal", "then P18 Normal")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyPlay")], ["0 LP", "Start first settlement"], "the P20 profile starts fresh")
	for talent in ["food", "wood", "stone", "preparedness", "pace", "rerolls", "fortune"]:
		_check(_node(ui, "Talent_" + talent) != null, "talent shown: " + talent)
	_check(_visible(ui, "LegacyAchievementsCard"), "the Legacy Achievements")
	var list: Array = P20D.achievements_view(P20D.no_achievements())
	for entry in list:
		_check_eq(_text(ui, "Achievement_" + str(entry["id"])), P20Text.achievement_row(entry, [], P20D.no_achievements()), "locked with its requirement: " + str(entry["id"]))
		_check_has(_text(ui, "Achievement_" + str(entry["id"])), str(entry["requirement"]), "the exact requirement: " + str(entry["id"]))
	_check_has(_text(ui, "Achievement_ambitions"), "Best so far: 0 LP of 5", "the locked progress")
	_check(not _visible(ui, "AmbitionTiersCard"), "no Ambition tiers while the Ambitions are locked")
	_check(not _text(ui, "Achievement_ambitions").contains("Buy") and not _text(ui, "Achievement_hard").contains(" cost"), "never bought")
	_check_eq(_p20_files(dir), 0, "menus and the Legacy screen create no run and write nothing")
	await _unmount(ui)


func _routes_p20() -> void:
	var dir := _fresh_dir("p20_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p19", P19_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_ambition_trial", P19_SCENE, "ambition_trial", "challenges"],
		["Home_archive", "Archive_p18", P18_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_guild_charter", P18_SCENE, "guild_charter", "challenges"],
		["Home_challenges", "Challenge_charter", P17_SCENE, "charter", "challenges"], ["Home_archive", "Archive_p16", P16_SCENE, "normal", "archive"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P20_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	_check_eq(_p20_files(dir), 0, "leaving for an earlier scene writes nothing here")
	await _unmount(ui)
	# P19 Normal opens directly in the P19 scene, saves and rules; Back returns to P20.
	var save := _fresh_dir("p20_route_p19")
	var old = await _mount_routed_p20(P19_SCENE, "normal", "archive", save)
	var controller = old.get_controller()
	_check(controller != null and controller is P19C and not controller is P20C, "P19 Normal opens under the P19 rules")
	if controller != null:
		_check_eq(controller.get_directory(), save + "/normal", "its own unchanged save")
		_check(_node(old, "DifficultyOverlay") == null and _node(old, "LegacyAchievementsCard") == null, "the P19 scene has no difficulty")
		await _tap_node(old, "NavOverview")
		await _tap_node(old, "RegionBegin")
		_check(_visible(old, "AmbitionOverlay"), "P19: Begin opens the Ambition choice, as before")
		await _tap_amb(old, "AmbitionInspect")
		var before := _routes.size()
		await _tap_node(old, "Scenarios")
		_check_eq(_routes.size(), before + 1, "Back from P19 Normal returns to the P20 menu")
		if _routes.size() == before + 1:
			_check_eq([_routes.back()[0], _routes.back()[1].view], [P20_SCENE, "archive"], "to the archive")
	_check(not DirAccess.dir_exists_absolute(save + "/difficulty_trial") and not DirAccess.dir_exists_absolute(save + "/trial_records"),
		"P19 writes only its own directories")
	await _unmount(old)
	# The Ambition Trial stays playable in the P19 scene.
	var trial_save := _fresh_dir("p20_route_trial")
	var trial = await _mount_routed_p20(P19_SCENE, "ambition_trial", "challenges", trial_save)
	var tc = trial.get_controller()
	_check(tc != null and tc is P19C and not tc is P20C and tc.is_trial(), "the Ambition Trial opens under the P19 rules")
	if tc != null:
		_check_eq(tc.get_directory(), trial_save + "/ambition_trial", "its own practice slot")
		_check_has(_text(trial, "TrialKicker"), "Ambition Trial", "the P19 Trial card, unchanged")
	await _unmount(trial)


# --- P20 Normal: the three gate states ------------------------------------------------------

## A fresh profile: both gates closed; the region and the cards as before.
func _fresh_p20() -> void:
	var dir := _fresh_dir("p20_fresh")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p20(ui)
	_check(controller != null and controller.get_p20_key() == "normal" and not controller.is_practice(), "P20 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot under the P20 save root")
	_check_eq(_sub_files(dir, "normal"), 1, "the opening is written before the reveal is shown")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "DifficultyOverlay") and not _visible(ui, "AmbitionOverlay"), "no difficulty and no Ambition screen")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionBegin"), "the region reveal first")
	_check(not _visible(ui, "AmbitionCard") and not _own(ui, "DifficultyChip"), "no Ambition card and no difficulty chip")
	_check_has(_text(ui, "SealHint"), "Begin", "the reveal hint, not the difficulty")
	_check(not _text(ui, "SealHint").contains("difficulty"), "nothing about a difficulty")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "CardOverlay") and not _visible(ui, "AmbitionOverlay"), "Begin opens the card choice directly")
	_check(await _claim_via_ui(ui, _ids(controller.get_offer_view())[0]), "claim the first card")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	var run := controller.get_run()
	_check_eq(_text(ui, "ScoreTitle"), "Score %s  ·  Normal run %d  ·  %s if it ended now" % [ChronicleFeedback.number(int(run["total"])), int(run["serial"]),
		LegacyText.lp(LegacyRule.award_lp(int(run["total"])))], "the P12 score line, unchanged")
	_check(await _seal_via_ui(ui), "seal March 1250")
	_check_eq(int(controller.get_run()["months"]), 1, "one month sealed")
	var outlook := controller.get_world_pressure()
	_check_eq(_text(ui, "CrisisPressureChipText"), "World pressure %d · %s" % [outlook["pressure"], outlook["label"]], "the World Pressure chip, unchanged")
	_check_eq(int(outlook["pressure"]), int(outlook["base_pressure"]), "Normal pressure is the base pressure")
	_check(not _own(ui, "HardPoliticsChip"), "no Hard political chip")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavChronicle")
	_check(not _visible(ui, "ChronicleDifficulty") and not _visible(ui, "ChronicleAmbition"), "no difficulty or Ambition in the Chronicle")
	await _tap_node(ui, "NavOverview")
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	_check(not _visible(ui, "DifficultyOverlay") and not _p20(ui).has_pending_difficulty(), "no screen after a cold reopen")
	_check_eq(_sub_files(dir, "records") + _sub_files(dir, "profile"), 0, "no record or award while the run is active")
	await _unmount(ui)


## The Ambitions open, Hard locked: the Ambition after the region, no
## difficulty choice.
func _one_gate_p20() -> void:
	var dir := _fresh_dir("p20_one_gate")
	_p20_seed(dir, [_p20_record(1, 500)])
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_legacy")
	var achieved := {"ambitions": true, "ambitions_by": 1, "hard": false, "hard_by": 0}
	var list := P20D.achievements_view(achieved)
	_check_eq(_text(ui, "Achievement_ambitions"), P20Text.achievement_row(list[0], [], achieved), "the Ambitions unlocked by run 1")
	_check_has(_text(ui, "Achievement_ambitions"), "unlocked by run 1", "who opened it")
	_check_has(_text(ui, "Achievement_hard"), "locked", "Hard still locked")
	_check_has(_text(ui, "Achievement_hard"), "No Ambition completed", "Hard's progress")
	_check(_visible(ui, "AmbitionTiersCard"), "the Ambition tiers once the Ambitions are open")
	await _tap_menu(ui, "LegacyPlay")
	var controller := _p20(ui)
	_check(controller != null and int(controller.get_run()["serial"]) == 2, "the next settlement")
	if controller == null:
		await _unmount(ui)
		return
	_check(not controller.has_pending_difficulty() and controller.has_pending_ambition(), "the Ambition, not the difficulty")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "DifficultyOverlay") and _visible(ui, "RegionBegin"), "no difficulty dialog: the region reveal first")
	_check(not _own(ui, "DifficultyChip"), "no difficulty chip while Hard is locked")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "AmbitionOverlay") and not _visible(ui, "CardOverlay"), "Begin opens the Ambition, then the cards")
	_check(not controller.choose_difficulty({"generation": controller.get_seal_token()}, "hard"), "Hard is refused")
	_check(await _choose_via_ui(ui, "thriving", 1), "choose Thriving population I")
	_check(_visible(ui, "CardOverlay"), "then the first card")
	await _unmount(ui)


## Both gates open: difficulty, region, Ambition, cards; Hard shown.
func _both_p20() -> void:
	var dir := _fresh_dir("p20_both")
	_p20_seed_both(dir)
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_legacy")
	_check_has(_text(ui, "Achievement_hard"), "unlocked by run 2", "Hard opened by run 2")
	await _tap_menu(ui, "LegacyPlay")
	var controller := _p20(ui)
	_check(controller != null and int(controller.get_run()["serial"]) == 3 and controller.has_pending_difficulty(), "run 3 offers the difficulty first")
	if controller == null:
		await _unmount(ui)
		return
	var files := _sub_files(dir, "normal")
	_check_eq(files, 1, "the opening is saved before the choice is shown")
	_check(_visible(ui, "DifficultyOverlay"), "the difficulty dialog")
	_check(not _visible(ui, "RegionCard") and not _visible(ui, "RegionBegin"), "the region is not revealed before the difficulty")
	_check(not _visible(ui, "AmbitionOverlay") and not _visible(ui, "CardOverlay"), "no Ambition or card before the difficulty")
	_check(_disabled(ui, "SealButton"), "no Seal before the difficulty")
	_check_eq(_text(ui, "SealHint"), P20Text.seal_hint_pending(), "the Seal says why")
	_check(_node(ui, "DifficultyInspect") == null, "no Inspect town: no bypass")
	_check_eq(_text(ui, "DifficultyModalKicker"), P20Text.modal_kicker(false), "before the region, once per run")
	var view := controller.get_difficulty_view()
	for option in view["options"]:
		var level := str(option["level"])
		_check(_visible(ui, "DifficultyFace_" + level) and _visible(ui, "DifficultyChoose_" + level) and not _disabled(ui, "DifficultyChoose_" + level), "offered: " + level)
		_check_eq(_text(ui, "DifficultyFacts_" + level), P20Text.face_facts(option), "the exact rules: " + level)
		_check(not _visible(ui, "DifficultySuggested_" + level), "no practice badge in a real run: " + level)
	_check_has(_text(ui, "DifficultyFacts_hard"), "×1.5", "Hard names its score factor")
	_check(not _text(ui, "DifficultyFacts_normal").contains("×1.5"), "Normal has no extra multiplier")
	# Every later step is refused while the difficulty is open.
	var offer := controller.get_offer_view()
	_check(not controller.acknowledge_region(), "no reveal before the difficulty")
	_check(not controller.choose_card(offer["token"], _ids(offer)[0]), "no card before the difficulty")
	_check(not controller.choose_ambition(controller.get_ambition_view().get("token", {}), "thriving", 1), "no Ambition before the difficulty")
	_check(not controller.can_seal() and not controller.seal(controller.get_seal_token()), "no Seal before the difficulty")
	_check_eq(_sub_files(dir, "normal"), files, "refused commands write nothing")
	# Back to menu, Android Back, a pause and a cold reopen keep the same open choice.
	var pending := _difficulty_json(view)
	await _tap_difficulty(ui, "DifficultyLeave")
	_check(_visible(ui, "ScenarioSelector") and not _visible(ui, "DifficultyOverlay"), "Back to menu leaves the open choice")
	await _tap_menu(ui, "Home_normal")
	controller = _p20(ui)
	_check_eq(_difficulty_json(controller.get_difficulty_view()), pending, "the same choice and token from the menu")
	ui.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	await _frames(2)
	_check(_visible(ui, "ScenarioSelector"), "Android Back on the dialog leaves to the menu, deciding nothing")
	await _tap_menu(ui, "Home_normal")
	controller = _p20(ui)
	ui.notification(Node.NOTIFICATION_APPLICATION_PAUSED)
	await _frames(2)
	ui.notification(Node.NOTIFICATION_APPLICATION_RESUMED)
	await _frames(2)
	_check(_visible(ui, "DifficultyOverlay") and controller.has_pending_difficulty(), "a pause and resume keep the choice open")
	_check_eq(_sub_files(dir, "normal"), files, "leaving, Back and a pause write nothing")
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	controller = _p20(ui)
	_check(controller.has_pending_difficulty() and _visible(ui, "DifficultyOverlay"), "the choice is still open after a cold reopen")
	_check_eq(_difficulty_json(controller.get_difficulty_view()), pending, "the same open choice and token after a cold reopen")
	_check_eq(_sub_files(dir, "normal"), files, "reopening writes nothing")
	# Cancel keeps it open; Hard through the confirmation.
	await _tap_difficulty(ui, "DifficultyChoose_hard")
	_check(_visible(ui, "ConfirmOverlay"), "a choice asks first")
	_check_has(_text(ui, "ConfirmLabel"), "cannot be changed", "the choice is irrevocable")
	_check_has(_text(ui, "ConfirmLabel"), "×1.5", "the confirmation names the factor")
	await _tap_node(ui, "ConfirmCancel")
	_check(controller.has_pending_difficulty() and _sub_files(dir, "normal") == files, "cancel decides nothing")
	var token: Dictionary = controller.get_difficulty_view()["token"]
	_check(await _choose_difficulty_via_ui(ui, "hard"), "choose Hard through the dialog")
	_check_eq(_sub_files(dir, "normal"), files + 1, "the decision was saved before it was shown (one generation)")
	_check(not _visible(ui, "DifficultyOverlay"), "the dialog closes")
	await _tap_node(ui, "NavOverview")
	_check_eq(_text(ui, "DifficultyResult"), P20Text.decided_line(controller.get_difficulty_view()), "the decision is shown on the region card")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionBegin"), "then the region reveal")
	_check(not controller.choose_difficulty(token, "normal") and not controller.choose_difficulty({"generation": controller.get_seal_token()}, "normal"),
		"irrevocable: the old token and a repeat are refused")
	_check_eq(_sub_files(dir, "normal"), files + 1, "refused decisions write nothing (no duplicate transition)")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "AmbitionOverlay") and not _visible(ui, "CardOverlay"), "then the Ambition")
	_check(await _choose_via_ui(ui, "thriving", 1), "choose Thriving population I")
	_check(_visible(ui, "CardOverlay"), "then the first card")
	_check(await _claim_via_ui(ui, _p19_pick(controller.get_offer_view(), "")), "claim the first card")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	var d := controller.get_difficulty_view()
	_check(_visible(ui, "DifficultyChip") and _text(ui, "DifficultyChipText") == P20Text.chip_text(d), "Hard on Overview, compact")
	_check_eq(_text(ui, "DifficultyChipText"), "Hard · score ×1.5", "the only multiplier shown")
	_check(await _seal_via_ui(ui), "seal a Hard month")
	_check_eq(int(controller.get_run()["months"]), 1, "one Hard month sealed")
	var score := controller.get_score_view()
	_check_eq(int(score["final"]), P20D.final_score("hard", int(score["base_total"])), "final = floor(base x 3 / 2)")
	_check_eq(int(score["lp"]), LegacyRule.award_lp(int(score["final"])), "LP if it ended now from the final score")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardReport")
	else:
		await _tap_node(ui, "LastMonth")
	_check(_visible(ui, "ReportOverlay"), "the report opens")
	var report: Dictionary = controller.get_last_outcome().get("difficulty", {})
	_check_eq(str(report.get("level", "")), "hard", "the Seal reports Hard")
	_check_eq(_text(ui, "ReportDifficultyRow_text"), P20Text.report_line(report), "the report names the Hard month")
	await _tap_node(ui, "ReportClose")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check_eq(_text(ui, "ScoreTitle"), P20Text.score_title(score, 3, false, false), "base -> final with the factor on Overview")
	var outlook := controller.get_world_pressure()
	_check_eq(_text(ui, "CrisisPressureChipText"), P20Text.pressure_chip(outlook), "World Pressure with its Hard and base value")
	_check_eq(int(outlook["pressure"]), P20D.pressure_at("hard", 1250 * 12 + 2 + controller.get_baseline().month - 1), "the effective Hard pressure")
	var month := controller.get_political_forecast()
	_check_eq(_own(ui, "HardPoliticsChip"), not P20Text.politics_chip(month).is_empty(), "the Hard political chip only when Hard adds something")
	if _own(ui, "HardPoliticsChip"):
		_check_eq(_text(ui, "HardPoliticsChipText"), P20Text.politics_chip(month), "the month's Hard extras")
	await _tap_node(ui, "NavChronicle")
	_check(_visible(ui, "ChronicleDifficulty"), "the difficulty in the Chronicle")
	_check_eq(_text(ui, "ChronicleDifficultyText"), P20Text.chronicle_line(controller.get_difficulty_view()), "base and final score in the Chronicle")
	_check_has(_text(ui, "ScenarioTitle"), "HARD", "the run title names Hard")
	for row in controller.get_chronicle():
		_check_eq(int(row.get("multiplier_bp", 10000)), 10000, "a Chronicle row keeps the P12 multiplier 1.0")
		_check_eq(int(row["pressure"]), P20D.pressure_at("hard", int(row["index"])), "a Chronicle row shows the Hard World Pressure")
	# Stage C2: Debug offers the compact P20 replay next to the P19 one; it
	# runs only when asked (one press: two in-memory Proving Ground routes).
	await _tap_node(ui, "NavDebug")
	_check(_visible(ui, "P20ReplayCard") and _visible(ui, "P20ReplayRun"), "Debug offers the P20 difficulty replay")
	_check_eq(_text(ui, "P20ReplayRun"), "P20 difficulty replay", "the P20 replay button label")
	_check_eq(_text(ui, "P20ReplayStatus"), "P20 difficulty replay: not run", "the P20 replay is not run until asked")
	_check(ui.get_p20_replay_result().is_empty(), "nothing ran when the scene or Debug opened")
	_check(_visible(ui, "P19ReplayCard") and _visible(ui, "P18ReplayCard"), "Debug keeps the P19 and P18 replays")
	_check_eq(_text(ui, "P19ReplayStatus"), "P19 ambitions replay: not run", "the P19 replay is not run either")
	var saved := _sub_files(dir, "normal") + _sub_files(dir, "records") + _sub_files(dir, "profile")
	var untouched := _difficulty_json(controller.get_difficulty_view())
	await _tap_node(ui, "P20ReplayRun")
	for _i in 20:
		if not ui.get_p20_replay_result().is_empty():
			break
		await _frames(1)
	var replayed: Dictionary = ui.get_p20_replay_result()
	_check(not replayed.is_empty(), "the P20 replay ran once when asked")
	if not replayed.is_empty():
		_check_eq(_text(ui, "P20ReplayStatus"), P20Compact.format_status(replayed), "the status line is the replay's own")
		_check(replayed.ok and replayed.complete and replayed.agree and replayed.route, "the compact replay agrees with itself and keeps the route: " + _text(ui, "P20ReplayStatus"))
		_check_eq(int(replayed.months), P20Compact.EXPECTED_SEALS + 2, "10 + 2 Proving Ground Seals")
		_check_eq(str(replayed.trial.get("level", "")), "hard", "the replayed route is on Hard")
		_check(not _disabled(ui, "P20ReplayRun"), "the button is enabled again")
	_check_eq(_sub_files(dir, "normal") + _sub_files(dir, "records") + _sub_files(dir, "profile"), saved, "the replay writes no save, record or award")
	_check_eq(_difficulty_json(controller.get_difficulty_view()), untouched, "the run is untouched")
	var fake := {"complete": true, "agree": true, "route": true, "pinned": false, "ok": true, "sha256": "0123456789abcdef", "expected": "", "errors": [], "trial": {}}
	_check_eq(P20Compact.format_status(fake), "P20 difficulty replay: SELF-MATCH (01234567, not pinned)", "unpinned: never a MATCH")
	fake.merge({"pinned": true, "ok": false, "expected": "fedcba9876543210"}, true)
	_check_eq(P20Compact.format_status(fake), "P20 difficulty replay: FAIL (01234567, expected fedcba98)", "a pinned mismatch fails")
	fake.merge({"complete": false, "errors": ["compact: x"]}, true)
	_check_eq(P20Compact.format_status(fake), "P20 difficulty replay: FAIL (compact: x)", "an incomplete replay fails with its error")
	await _tap_node(ui, "NavOverview")
	# Abandoning names Hard (cancelled here).
	await _tap_node(ui, "RestartScenario")
	_check(_visible(ui, "ConfirmOverlay"), "abandoning asks first")
	_check_has(_text(ui, "ConfirmLabel"), "on Hard", "abandoning names the difficulty")
	_check_has(_text(ui, "ConfirmLabel"), "no achievement", "and that it opens nothing")
	await _tap_node(ui, "ConfirmCancel")
	var decided := _difficulty_json(controller.get_difficulty_view())
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	controller = _p20(ui)
	_check_eq(_difficulty_json(controller.get_difficulty_view()), decided, "Hard and its scores after a cold reopen")
	_check(not _visible(ui, "DifficultyOverlay"), "no choice after the decision")
	_check_eq(_sub_files(dir, "records"), 2, "an active run writes no record")
	await _unmount(ui)


## A failed difficulty write: not shown, retried; another discarded, then
## decided again.
func _fault_p20() -> void:
	for mode in ["retry", "discard"]:
		var dir := _fresh_dir("p20_fault_" + mode)
		_p20_seed_both(dir, true)
		var io := P20FaultIO.new()
		var ui = await _launch_p11(dir, BASE, 1.0, Vector4.ZERO, io)
		await _tap_menu(ui, "Home_normal")
		var controller := _p20(ui)
		if controller == null or not controller.has_pending_difficulty():
			_check(false, mode + ": the difficulty is open")
			await _unmount(ui)
			continue
		var files := _sub_files(dir, "normal")
		io.fail_write = true
		await _tap_difficulty(ui, "DifficultyChoose_hard")
		await _tap_node(ui, "ConfirmOk")
		await _frames(2)
		_check_eq(controller.get_phase(), ControllerScript.Phase.SAVE_FAILED, mode + ": the failed write is reported")
		_check(controller.has_pending_difficulty() and _sub_files(dir, "normal") == files, mode + ": nothing decided or written")
		_check(not _visible(ui, "DifficultyOverlay"), mode + ": the dialog steps aside for the save problem")
		_check(_visible(ui, "RetryButton") and _visible(ui, "DiscardButton"), mode + ": retry and discard are offered")
		_check(not controller.choose_difficulty(controller.get_difficulty_view().get("token", {"generation": controller.get_seal_token()}), "normal"),
			mode + ": no other decision while the failed one waits")
		io.fail_write = false
		if mode == "retry":
			await _tap_node(ui, "RetryButton")
			await _frames(2)
			_check_eq(controller.get_difficulty_view()["level"], "hard", "retry: the same decision is saved")
			_check_eq(_sub_files(dir, "normal"), files + 1, "retry: exactly one generation")
			_check(not _visible(ui, "DifficultyOverlay") and controller.get_phase() == ControllerScript.Phase.READY, "retry: on to the region")
		else:
			await _tap_node(ui, "DiscardButton")
			if _visible(ui, "ConfirmOverlay"):
				await _tap_node(ui, "ConfirmOk")
			await _frames(2)
			_check(controller.has_pending_difficulty() and _visible(ui, "DifficultyOverlay"), "discard: the choice is open again")
			_check(await _choose_difficulty_via_ui(ui, "normal"), "discard: a different decision afterwards")
			_check_eq(_sub_files(dir, "normal"), files + 1, "discard: exactly one generation")
		await _unmount(ui)
		var cold := P20C.new("normal", dir)
		_check(cold.open() and cold.get_difficulty_view()["level"] == ("hard" if mode == "retry" else "normal"), mode + ": the decision after a cold reopen")


# --- Run end -----------------------------------------------------------------------------------

## An ended Normal run that completes Thriving population I with the
## Ambitions open: its award (score LP + the fixed reward) and the Hard
## achievement it opens, shown once and the same after a cold reopen.
func _reward_p20() -> void:
	var dir := _fresh_dir("p20_reward")
	_p20_seed(dir, [_p20_record(1, 500)])
	var ended := _p20_terminal(2, {"ambitions": true, "hard": false}, "normal", "thriving", 1, P19A.all_tier_one(), 0)
	if ended.is_empty():
		_check(false, "an overthrown P20 run 2 could be built")
		return
	_check(ended[2], "the genuine run 2 completed Thriving population I before its overthrow")
	_check(_p20_write(dir + "/normal", ended[0], ended[1]), "the terminal P20 slot is saved")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p20(ui)
	_check(controller != null and controller.is_terminal(), "the ended run opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_final_state(), "saved", "record and award saved on open")
	var award := controller.get_award()
	var lp := LegacyRule.award_lp(int(ended[0].total)) + 1
	_check_eq([int(award.get("lp", -1)), int(award.get("ambition_lp", -1)), str(award.get("difficulty", "")), int(award.get("base_score", -1))],
		[lp, 1, "normal", int(ended[0].total)], "Normal: floor(score / 100) + 1 LP")
	var profile := controller.get_profile_view()
	var line := P20Text.award_line(award, controller.get_ambition_view(), controller.get_award_preview(), "saved", int(profile["balance"]), profile["achievements"])
	_check_eq(_text(ui, "RunRecord"), line, "the final result shows the award breakdown")
	_check_has(line, "+ 1 LP for Thriving population I (fixed, never multiplied)", "the fixed Ambition reward, separately")
	_check_has(line, "Final score %s (Normal)" % ChronicleFeedback.number(int(award["score"])), "the Normal final score")
	_check_has(line, "Achievement unlocked: Hard difficulty", "the achievement it opened")
	_check(not line.contains("×"), "no multiplier on Normal")
	_check_eq(_text(ui, "RunEndTitle"), P20Text.end_title("overthrown", int(ended[0].total), int(award["score"]), "normal"), "the run end title")
	var files := [_sub_files(dir, "records"), _sub_files(dir, "profile")]
	_check_eq(files, [2, 2], "two records and two awards (run 1 earned from its record)")
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	_check_eq(_text(ui, "RunRecord"), line, "the same result after a cold reopen")
	_check_eq([_sub_files(dir, "records"), _sub_files(dir, "profile")], files, "no duplicate record or award")
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_legacy")
	_check_has(_text(ui, "Achievement_hard"), "unlocked by run 2", "Hard unlocked on the Legacy screen")
	_check_eq(_text(ui, "LegacyRun"), P20Text.last_run_line(award), "the last run's award breakdown")
	_check_eq([_sub_files(dir, "records"), _sub_files(dir, "profile")], files, "the Legacy screen writes nothing")
	await _tap_menu(ui, "LegacyPlay")
	controller = _p20(ui)
	_check(controller != null and int(controller.get_run()["serial"]) == 3 and _visible(ui, "DifficultyOverlay"), "the next settlement starts with the difficulty")
	await _unmount(ui)


## An ended Hard run: the factor once on the run total, never per month.
func _hard_end_p20() -> void:
	var dir := _fresh_dir("p20_hard_end")
	_p20_seed_both(dir)
	var ended := _p20_terminal(3, P20D.open_gates(), "hard", "none", 0, {"local": 1, "specialization": 1, "thriving": 2, "trade": 1}, 18)
	if ended.is_empty():
		_check(false, "an overthrown Hard run could be built")
		return
	var state: Variant = ended[0]
	_check(_p20_write(dir + "/normal", state, ended[1]), "the terminal Hard slot is saved")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p20(ui)
	_check(controller != null and controller.is_terminal() and controller.get_final_state() == "saved", "the ended Hard run is recorded and awarded")
	if controller == null:
		await _unmount(ui)
		return
	var base := int(state.total)
	var final := P20D.final_score("hard", base)
	var award := controller.get_award()
	_check_eq([int(award["base_score"]), int(award["score"]), int(award["lp"]), str(award["difficulty"])], [base, final, LegacyRule.award_lp(final), "hard"],
		"one award: floor(final / 100) LP of the final score")
	var rows := controller.get_chronicle()
	var sum := int(controller.get_folded().get("points", 0))
	for row in rows:
		sum += int(row["points"])
		_check_eq(int(row.get("multiplier_bp", 10000)), 10000, "no per-month multiplier")
	_check_eq(sum, base, "the base score is the sum of the unmultiplied monthly points")
	var profile := controller.get_profile_view()
	var line := P20Text.award_line(award, controller.get_ambition_view(), controller.get_award_preview(), "saved", int(profile["balance"]), profile["achievements"])
	_check_eq(_text(ui, "RunRecord"), line, "the award breakdown")
	_check_has(line, "Base score %s ×1.5 (Hard) = final score %s." % [ChronicleFeedback.number(base), ChronicleFeedback.number(final)], "base, factor and final, distinctly")
	_check_eq(_text(ui, "RunEndTitle"), P20Text.end_title("overthrown", base, final, "hard"), "the run end title names base and final")
	_check_eq(_text(ui, "ScoreTitle"), P20Text.score_title(controller.get_score_view(), 3, true, false), "the final score on Overview")
	await _tap_node(ui, "NavChronicle")
	_check_has(_text(ui, "RecordsHistory"), P20Text.record_line(controller.get_records().back()), "the record names Hard with base and final score")
	_check_has(_text(ui, "RecordsHistory"), "Run 1 · Normal", "earlier records name Normal")
	_check_eq(_text(ui, "ChronicleScore"), "%s → %s" % [ChronicleFeedback.number(base), ChronicleFeedback.number(final)], "the Chronicle total and final score")
	await _unmount(ui)


# --- Proving Ground -------------------------------------------------------------------------------

func _trial_p20() -> void:
	var dir := _fresh_dir("p20_trial")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_difficulty_trial")
	var controller := _p20(ui)
	_check(controller != null and controller.is_trial() and controller.is_practice(), "the Proving Ground opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/difficulty_trial", "separate practice slot")
	_check_eq(int(controller.get_run()["serial"]), P20C.P20_TRIAL_SERIAL, "fixed run number")
	controller.set_view_check(true)
	_check(_visible(ui, "DifficultyOverlay"), "the difficulty first, with both gates open in practice")
	_check_eq(_text(ui, "DifficultyModalKicker"), P20Text.modal_kicker(true), "practice")
	_check(_visible(ui, "DifficultySuggested_hard") and _text(ui, "DifficultySuggested_hard") == P20Text.face_badge("hard", true), "Hard is the suggested route")
	_check(_visible(ui, "DifficultySuggested_normal") and _text(ui, "DifficultySuggested_normal") == P20Text.face_badge("normal", true), "Normal is named as failing")
	await _tap_difficulty(ui, "DifficultyLeave")
	await _tap_menu(ui, "Challenge_difficulty_trial")
	controller = _p20(ui)
	controller.set_view_check(true)
	_check(controller.has_pending_difficulty(), "Back to menu keeps the practice choice open")
	var trial := controller.get_trial_view()
	_check_eq(_text(ui, "TrialKicker"), P20Text.trial_kicker(), "the Proving Ground card")
	_check_eq(_text(ui, "TrialObjectives"), P20Text.trial_objectives(trial), "three objectives")
	_check_eq(_text(ui, "TrialGoal"), P20Text.trial_goal(trial, controller.get_ambition_view()), "the goal with the real gates' requirements")
	for entry in trial["gates"]:
		_check_has(_text(ui, "TrialGoal"), str(entry["requirement"]), "the real requirement is shown: " + str(entry["id"]))
	var first := _ids(controller.get_offer_view())
	# Normal fails the attempt; Restart from Overview opens the choice again.
	await _tap_difficulty(ui, "DifficultyChoose_normal")
	_check_has(_text(ui, "ConfirmLabel"), "ends as failed", "the practice confirmation names the failure")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq(controller.get_trial_view()["status"], "failed", "Normal fails the Proving Ground")
	await _tap_node(ui, "NavOverview")
	_check_has(_text(ui, "TrialProgress"), "played on Hard", "the failure is explained")
	_check(_disabled(ui, "SealButton"), "a failed attempt stops the Seal")
	await _tap_node(ui, "TrialRestart")
	_check_has(_text(ui, "ConfirmLabel"), "Restart the Proving Ground", "the Proving Ground restart question")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check(controller.has_pending_difficulty() and _visible(ui, "DifficultyOverlay"), "the difficulty is open again after the restart")
	_check_eq(_ids(controller.get_offer_view()), first, "the same opening hand after the restart")
	# Hard, Begin, the Ambition: Restart from the card dialog.
	_check(await _choose_difficulty_via_ui(ui, "hard"), "choose Hard")
	await _begin(ui)
	_check(_visible(ui, "AmbitionOverlay"), "then the Ambition")
	_check_eq(_text(ui, "AmbitionModalKicker"), "Practice · Tier I", "practice, Tier I")
	_check(_visible(ui, "AmbitionSuggested_thriving") and not _visible(ui, "AmbitionSuggested_trade"), "only the tuned goal is marked as suggested")
	for family in P19A.FAMILIES:
		_check_eq(_text(ui, "AmbitionLocked_" + family), P20Text.ambition_locked_line(), "Tier I only in the Proving Ground: " + family)
	_check_eq(_text(ui, "AmbitionNote"), P20Text.ambition_decline_note(), "No Ambition fails it")
	await _tap_amb(ui, "AmbitionChoose_thriving_1")
	_check_has(_text(ui, "ConfirmLabel"), "Practice only", "the practice Ambition confirmation")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check(_visible(ui, "CardOverlay") and _visible(ui, "CardRestart"), "the card choice with Restart challenge")
	var archived := _sub_files(dir + "/difficulty_trial", P20Practice.ARCHIVE)
	_check(await _tap_card(ui, "CardRestart"), "Restart from the card dialog")
	_check_has(_text(ui, "ConfirmLabel"), "Restart the Proving Ground", "the card dialog restart asks first")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check(controller.has_pending_difficulty(), "the difficulty is open again")
	_check_eq(_ids(controller.get_offer_view()), first, "the same opening hand")
	_check(_sub_files(dir + "/difficulty_trial", P20Practice.ARCHIVE) > archived, "the older attempt is archived, not deleted")
	# The tuned route through the pages.
	_check(await _choose_difficulty_via_ui(ui, "hard"), "choose Hard again")
	await _begin(ui)
	_check(await _choose_via_ui(ui, "thriving", 1), "choose Thriving population I")
	var cards := PackedStringArray()
	var seals := 0
	while controller.get_trial_view()["status"] == "active" and seals < 40:
		var guard := 0
		while controller.has_pending_offer() and guard < 12:
			guard += 1
			var hint := controller.get_trial_card_hint()
			var pick := _p19_pick(controller.get_offer_view(), str(hint.get("card", "")))
			if not str(hint.get("card", "")).is_empty():
				_check_has(_text(ui, "CardGuide"), str(hint["label"]), "the dialog names the suggested card")
			cards.append(pick)
			if not await _claim_via_ui(ui, pick):
				_check(false, "Proving Ground card %s" % pick)
				break
		if controller.has_pending_offer() or controller.get_trial_view()["status"] != "active":
			break
		await _tap_node(ui, "NavOverview")
		_check_eq(_text(ui, "TrialProgress"), P20Text.trial_short(controller.get_trial_view(), controller.get_ambition_view()), "live progress")
		_check(not _disabled(ui, "TrialSuggestedPlan"), "the suggested preparation before each Seal")
		await _tap_node(ui, "TrialSuggestedPlan")
		if not await _seal_via_ui(ui):
			_check(false, "Proving Ground Seal %d" % (seals + 1))
			break
		seals += 1
	var final := controller.get_trial_view()
	print("test_p20_ui_flow Proving Ground route: seals=%d cards=%s -> %s" % [seals, ",".join(cards), JSON.stringify(final)])
	_check_eq(final["status"], "complete", "the Proving Ground completes on Hard through the pages")
	_check_eq([seals, ",".join(cards)], [P20_ROUTE_SEALS, P20_ROUTE_CARDS], "the verified route through the pages (route sentinel)")
	_check(_disabled(ui, "SealButton"), "no Seal after completion")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "TrialEnd") and _text(ui, "TrialEnd") == P20Text.trial_end(final), "the Proving Ground says it is complete")
	_check_eq(_text(ui, "TrialObjectives"), P20Text.trial_objectives(final), "every objective done")
	_check(not _text(ui, "TrialObjectives").contains("To do"), "nothing left to do")
	_check(controller.get_award().is_empty() and controller.get_award_preview() == -1, "no Legacy Points")
	for sub in ["normal", "records", "profile", "trial_records", "trial_profile"]:
		_check_eq(_sub_files(dir, sub), 0, "practice writes nothing in " + sub)
	_check_eq(controller.get_profile_view()["achievements"], P20D.no_achievements(), "practice opens no achievement")
	_check_eq(controller.get_view_stats()["mutated"], 0, "the practice pages never mutate shared view copies")
	# No Ambition ends an attempt as failed.
	await _tap_node(ui, "TrialRestart")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check(await _choose_difficulty_via_ui(ui, "hard"), "Hard once more")
	await _begin(ui)
	await _tap_amb(ui, "AmbitionDecline")
	_check_has(_text(ui, "ConfirmLabel"), "ends as failed", "No Ambition fails the Proving Ground")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq(controller.get_trial_view()["status"], "failed", "an attempt without an Ambition cannot be completed")
	_check_has(_text(ui, "TrialProgress"), "needs an Ambition", "the failure is explained")
	# Fast restarts and a cold reopen; older attempts archived, never deleted.
	var started := Time.get_ticks_msec()
	for i in 6:
		_check(controller.restart_challenge(controller.get_seal_token()), "restart %d" % (i + 1))
	var restarts := Time.get_ticks_msec() - started
	await _unmount(ui)
	started = Time.get_ticks_msec()
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_difficulty_trial")
	var reopen := Time.get_ticks_msec() - started
	print("test_p20_ui_flow Proving Ground timing restarts6_ms=%d menu_cold_reopen_ms=%d" % [restarts, reopen])
	controller = _p20(ui)
	_check(controller != null and controller.has_pending_difficulty() and _visible(ui, "DifficultyOverlay"), "the fresh attempt after a cold reopen")
	if controller != null:
		var active := _sub_files(dir, "difficulty_trial")
		var kept := _sub_files(dir + "/difficulty_trial", P20Practice.ARCHIVE)
		_check(kept > 0 and active + kept == controller.get_seal_token() + 1, "every attempt kept: one file per generation, none deleted")
	var real := P20ProfileScript.new(dir + "/profile", "normal")
	_check(real.reload() and real.balance() == 0 and real.gates() == P20D.closed_gates(), "the real P20 profile is untouched by practice")
	await _unmount(ui)


# --- Layout -----------------------------------------------------------------------------------------

## The difficulty dialog at a target size: inside the safe area, never
## clipped sideways, both choices and Back to menu reachable touch targets,
## the confirmation reachable; the Hard chip fits the page afterwards.
func _layout_p20(view: Vector2, scale: float, insets: Vector4) -> void:
	var label := "%dx%d x%s" % [int(view.x), int(view.y), str(scale)]
	var dir := _fresh_dir("p20_layout")
	_p20_seed_both(dir)
	var ui = await _launch_p11(dir, view, scale, insets)
	await _tap_menu(ui, "Home_normal")
	_check(_visible(ui, "DifficultyOverlay"), label + ": the difficulty choice")
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	var dialog := _node(ui, "DifficultyDialog") as Control
	_check(dialog != null and safe.encloses(dialog.get_global_rect()), "%s: the dialog inside the safe area (%s in %s)" % [label, dialog.get_global_rect() if dialog != null else Rect2(), safe])
	var scroll := _node(ui, "DifficultyScroll") as ScrollContainer
	var grid := _node(ui, "DifficultyGrid") as Control
	_check(scroll != null and grid != null and grid.get_combined_minimum_size().x <= scroll.size.x + 1, label + ": the levels are never clipped sideways")
	var tight := view.x / scale < 800.0
	_check_eq(scroll != null and scroll.is_ancestor_of(_node(ui, "DifficultyIntro")), tight, label + ": the explanation scrolls with the levels only on compact screens")
	for target in ["DifficultyChoose_normal", "DifficultyChoose_hard", "DifficultyLeave"]:
		var control := _node(ui, target) as Control
		_check(control != null and control.is_visible_in_tree(), "%s: %s shown" % [label, target])
		if control == null or scroll == null:
			continue
		if scroll.is_ancestor_of(control):
			scroll.ensure_control_visible(control)
			await _frames(2)
			_check(scroll.get_global_rect().grow(1).encloses(control.get_global_rect()), "%s: %s fully inside the scroller" % [label, target])
		var rect := control.get_global_rect()
		_check(safe.encloses(rect) and rect.size.y >= 44.0 * scale - 1.0, "%s: %s is a reachable touch target (%s)" % [label, target, rect])
	_check_eq(_text(ui, "DifficultyLeave"), "Menu" if tight else "Back to menu", label + ": the short label on compact screens")
	await _tap_difficulty(ui, "DifficultyChoose_hard")
	var ok := _node(ui, "ConfirmOk") as Control
	_check(ok != null and ok.is_visible_in_tree() and safe.encloses(ok.get_global_rect()), label + ": the confirmation is reachable")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	await _begin(ui)
	_check(_visible(ui, "AmbitionOverlay"), label + ": then the Ambition")
	var amb := _node(ui, "AmbitionDialog") as Control
	_check(amb != null and safe.encloses(amb.get_global_rect()), label + ": the Ambition dialog inside the safe area")
	_check(await _choose_via_ui(ui, "thriving", 1), label + ": choose Thriving population I")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	var page := _node(ui, "Scroll") as ScrollContainer
	for card_name in ["ScoreCard", "RegionCard"]:
		var card := _node(ui, card_name) as Control
		_check(page != null and card != null and card.is_visible_in_tree() and card.get_combined_minimum_size().x <= page.size.x + 1, "%s: %s fits the page" % [label, card_name])
	var chip := _node(ui, "DifficultyChip") as Control
	_check(chip != null and chip.is_visible_in_tree() and page != null and chip.get_global_rect().end.x <= page.get_global_rect().end.x + 1, label + ": the Hard chip fits")
	await _unmount(ui)
