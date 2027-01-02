extends "res://tests/test_p18_ui_flow.gd"
## Mount the configured P19 player scene with only the save location,
## storage, route handler and viewport injected; the same paired touch and
## emulated mouse stream as the P4-P18 suites. Checks the P19 menus (Normal,
## Legacy with seven talents and the Ambition tiers, one consolidated
## Challenges list with the Ambition Trial first and the Guild Charter second,
## an Archive with P18 Normal first), the routes to P18 Normal and the Guild
## Charter (the P18 scene, saves and rules) and Back to P19, P19 Normal
## through the pages (region reveal, then the Ambition choice before the first
## card: no card and no Seal until it is decided; four goals with their exact
## targets, rewards, trade-offs and distinct region hints; Tier I only on a
## fresh profile; an explicit No Ambition; the confirmation; the same open
## choice and token after a cold reopen; irrevocable; Overview progress, the
## report and the Chronicle; abandonment names the forfeited Ambition), an
## ended run's award breakdown shown once and the same after a cold reopen
## (one record, one award, Tier II open on the Legacy screen and offered in
## the next settlement), the Ambition Trial played through the pages (fixed
## run number, no suggested route for an untuned goal, restart from the card
## dialog with the same hands, the tuned route to completion, no record, no
## LP, No Ambition fails the attempt) and the Ambition dialog's layout at the
## target sizes with safe-area insets. Every displayed number is the
## controller's.
const P19C := preload("res://app/p19_month_controller.gd")
const P19Text := preload("res://ui/p19_feedback.gd")
const P19ProfileScript := preload("res://app/p19_profile.gd")
const P19A := preload("res://domain/p19_ambitions.gd")
const P19Slot := preload("res://domain/p19_state.gd")
const P19M := preload("res://domain/p19_month.gd")
const P19Legacy := preload("res://domain/p11_legacy.gd")
const P19Prog := preload("res://domain/p18_progression.gd")
const P19Guild := preload("res://app/p18_guild_fixture.gd")
const P19Store := preload("res://persistence/generation_store.gd")
const P19Codec := preload("res://persistence/p19_generation_codec.gd")
const P19WriteResult := preload("res://persistence/write_result.gd")
const P19_SCENE := "res://ui/p19_main.tscn"
const P19_CHALLENGE_IDS := ["ambition_trial", "guild_charter", "charter", "geography", "research", "production", "trade", "harvest", "legacy", "scoring",
	"governance", "compound", "crisis", "winter", "heating", "construction"]
const P19_ARCHIVED := ["p18", "p17", "p16", "p15", "p14", "p13", "p12", "p11", "p10", "p9", "p8", "p7", "p6", "p5"]
## The genuine Trial route's fallback cards (tests/test_p19_controller.gd).
const P19_PREFERRED := ["cottages", "farm", "granary", "market", "logging_camp"]


func _run() -> void:
	_suite = "test_p19_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p21_main.tscn", "player entry is P21; P19 retained and mounted directly")
	for scene in [P18_SCENE, P17_SCENE, P16_SCENE, P15_SCENE, P14_SCENE, P13_SCENE, P12_SCENE, P11_SCENE, P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _menus_p19()
	await _routes_p19()
	await _normal_p19()
	await _reward_p19()
	await _trial_p19()
	await _layout_p19(BASE, 1.0, Vector4.ZERO)
	await _layout_p19(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p19(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout_p19(Vector2(960, 600), 1.5, Vector4.ZERO)
	_finish()


func _mounted_scene() -> String:
	return P19_SCENE


func _p19(ui) -> P19C:
	return ui.get_controller() as P19C


func _p19_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "ambition_trial", "profile", "records", "trial_profile", "trial_records"]:
		count += _sub_files(dir, sub)
	return count


## Taps a control of the Ambition dialog after scrolling it into view.
func _tap_amb(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	var scroll := _node(ui, "AmbitionScroll") as ScrollContainer
	if control != null and scroll != null and scroll.is_ancestor_of(control) and control.is_visible_in_tree():
		scroll.ensure_control_visible(control)
		await _frames(2)
	return await _tap_node(ui, node_name)


## Chooses family tier through the dialog and its confirmation.
func _choose_via_ui(ui, family: String, tier: int) -> bool:
	if not _visible(ui, "AmbitionOverlay"):
		return false
	await _tap_amb(ui, "AmbitionChoose_%s_%d" % [family, tier])
	_check(_visible(ui, "ConfirmOverlay"), "a choice asks for confirmation")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	var view := _p19(ui).get_ambition_view()
	return view.get("status", "") == "chosen" and view.get("family", "") == family and int(view.get("tier", 0)) == tier


## Begin on Overview when the reveal is (again) pending in this session.
func _begin(ui) -> void:
	await _tap_node(ui, "NavOverview")
	if _visible(ui, "RegionBegin"):
		await _tap_node(ui, "RegionBegin")


func _ambition_json(view: Dictionary) -> String:
	var copy := view.duplicate(true)
	copy.erase("blocker")
	return JSON.stringify(copy, "", true)


func _p19_pick(view: Dictionary, preferred: String) -> String:
	var ids := _ids(view)
	if not preferred.is_empty() and ids.has(preferred):
		return preferred
	for id in P19_PREFERRED:
		if ids.has(id):
			return str(id)
	return str(ids[0])


## A genuine overthrown P19 run of serial with family tier in memory (the
## construction of tests/test_p19_controller.gd): the Guild warm-up cards
## (then preferred ones) and the suggested plan until the Ambition is
## complete (at most 40 months), then forced unrest until an overthrow.
## [state, outcome of the last Seal, completed] or [].
func _p19_terminal(serial: int, family: String, tier: int, unlocked: Dictionary) -> Array:
	var slot: Variant = P19Slot.open_p19(0, serial, P19Legacy.empty_ranks(), P19Prog.empty_ranks(), unlocked)
	var d: Variant = P19M.select(slot, P19M.choose_ambition_event(P19M.ambition_token(slot), family, tier))
	if not d.is_ok():
		return []
	slot = d.get_state()
	var outcome := {}
	for phase in ["grow", "fall"]:
		for month in 40:
			while not P19M.offer_view(slot).is_empty():
				var v := P19M.offer_view(slot)
				var index: int = (slot.cards["history"] as Array).size()
				slot = P19M.choose(slot, v["token"], _p19_pick(v, P19Guild.WARMUP[index] if index < P19Guild.WARMUP.size() else "")).get_state()
			if phase == "grow" and int(slot.ambition_progress()["complete_month"]) > 0:
				break
			var base: Variant = slot.duplicate_state()
			if phase == "fall":
				base.political = {"legitimacy": 0, "unrest": 100}
			var step: Variant = P19M.resolve(base, P19Guild.suggested_plan(base).freeze())
			if not step.is_ok():
				return []
			slot = step.get_state()
			outcome = step.get_outcome()
			if slot.is_finished():
				return [slot, outcome, int(slot.ambition_progress()["complete_month"]) > 0]
	return []


func _p19_write(dir: String, state: Variant, outcome: Dictionary) -> bool:
	DirAccess.make_dir_recursive_absolute(dir)
	var write: Variant = P19Store.new(dir, null, P19Codec.new("normal")).write_generation(state, outcome)
	return write.status == P19WriteResult.Status.COMMITTED


func _mount_routed_p19(scene_path: String, key: String, view: String, dir: String):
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
	LegacyRoute.offer(self, scene_path, key, P19_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


func _menus_p19() -> void:
	var dir := _fresh_dir("p19_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P19 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P19_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles.slice(0, 4), ["Ambition Trial", "Guild Charter", "Charter Year", "Timber Road"], "one consolidated list, the Ambition Trial first")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	for id in P19_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
	_check_eq(_text(ui, "Archive_p18"), "Specialization Normal", "P18 Normal is the first archived settlement")
	_check_eq(_text(ui, "Archive_p17"), "Milestone Cards Normal", "then P17 Normal")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyPlay")], ["0 LP", "Start first settlement"], "the P19 profile starts fresh")
	for talent in ["food", "wood", "stone", "preparedness", "pace", "rerolls", "fortune"]:
		_check(_node(ui, "Talent_" + talent) != null, "talent shown: " + talent)
	_check(_visible(ui, "AmbitionTiersCard"), "the Ambition tiers on the Legacy screen")
	for family in P19A.FAMILIES:
		_check_eq(_text(ui, "AmbitionUnlock_" + family), P19Text.tier_status(family, 1), "Tier I open: " + family)
	_check_eq(_p19_files(dir), 0, "menus and the Legacy screen create no run and write nothing")
	await _unmount(ui)


func _routes_p19() -> void:
	var dir := _fresh_dir("p19_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p18", P18_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_guild_charter", P18_SCENE, "guild_charter", "challenges"],
		["Home_archive", "Archive_p17", P17_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_charter", P17_SCENE, "charter", "challenges"],
		["Home_archive", "Archive_p16", P16_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_geography", P16_SCENE, "geography", "challenges"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P19_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	_check_eq(_p19_files(dir), 0, "leaving for an earlier scene writes nothing here")
	await _unmount(ui)
	# P18 Normal opens directly in the P18 scene, saves and rules; Back returns to P19.
	var save := _fresh_dir("p19_route_p18")
	var old = await _mount_routed_p19(P18_SCENE, "normal", "archive", save)
	var controller = old.get_controller()
	_check(controller != null and controller is P18C and not controller is P19C, "P18 Normal opens under the P18 rules")
	if controller != null:
		_check_eq(controller.get_directory(), save + "/normal", "its own unchanged save")
		_check(_node(old, "AmbitionOverlay") == null and _node(old, "AmbitionCard") == null, "the P18 scene has no Ambition")
		await _tap_node(old, "NavOverview")
		await _tap_node(old, "RegionBegin")
		_check(_visible(old, "CardOverlay"), "P18: Begin opens the card choice directly")
		var offer: Dictionary = controller.get_offer_view()
		_check(await _claim_via_ui(old, _ids(offer)[0]), "the P18 card is claimed")
		_check(await _seal_via_ui(old), "the P18 settlement can be played")
		if _visible(old, "CardOverlay"):
			await _tap_card(old, "CardInspect")
		var before := _routes.size()
		await _tap_node(old, "Scenarios")
		_check_eq(_routes.size(), before + 1, "Back from P18 Normal returns to the P19 menu")
		if _routes.size() == before + 1:
			_check_eq([_routes.back()[0], _routes.back()[1].view], [P19_SCENE, "archive"], "to the archive")
	_check(not DirAccess.dir_exists_absolute(save + "/ambition_trial") and not DirAccess.dir_exists_absolute(save + "/trial_records"),
		"P18 writes only its own directories")
	await _unmount(old)


func _normal_p19() -> void:
	var dir := _fresh_dir("p19_normal")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p19(ui)
	_check(controller != null and controller.get_p19_key() == "normal" and not controller.is_practice(), "P19 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot")
	_check_eq(_sub_files(dir, "normal"), 1, "the opening (region, hand and the open Ambition) is written before the reveal is shown")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionBegin"), "the region reveal first")
	_check(not _visible(ui, "AmbitionOverlay") and not _visible(ui, "CardOverlay"), "no Ambition or card choice before Begin")
	_check(_disabled(ui, "SealButton"), "no Seal before Begin")
	_check(_visible(ui, "AmbitionCard"), "the Ambition card on Overview")
	_check_eq(_text(ui, "AmbitionCardTitle"), "Not chosen yet", "the Ambition is still open")
	_check(_disabled(ui, "AmbitionOpen"), "no Ambition before Begin")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "AmbitionOverlay"), "Begin opens the Ambition choice")
	_check(not _visible(ui, "CardOverlay"), "the card choice waits for the Ambition")
	_check(_disabled(ui, "SealButton"), "no Seal while the Ambition is open")
	_check_has(_text(ui, "SealHint"), "Ambition", "the Seal says why")
	var view := controller.get_ambition_view()
	_check_eq(_text(ui, "AmbitionRegion"), P19Text.region_line(view), "the revealed region with per-goal effects")
	_check_eq(_text(ui, "AmbitionModalKicker"), "Optional · once per run", "optional, once per run")
	var hints := {}
	var options: Array = view["options"]
	for i in options.size():
		var family := str(options[i]["family"])
		_check(_visible(ui, "AmbitionFace_" + family), "goal shown: " + family)
		_check_eq(_text(ui, "AmbitionName_" + family), str(P19A.LABELS[family]), "goal name: " + family)
		_check(_visible(ui, "AmbitionChoose_%s_1" % family) and not _disabled(ui, "AmbitionChoose_%s_1" % family), "Tier I can be chosen: " + family)
		_check(not _visible(ui, "AmbitionChoose_%s_2" % family) and not _visible(ui, "AmbitionChoose_%s_3" % family), "Tiers II and III locked on a fresh profile: " + family)
		_check_eq(_text(ui, "AmbitionTier_%s_1" % family), P19Text.tier_text(options[i]["tiers"][0], false), "the exact target and reward: " + family)
		_check_has(_text(ui, "AmbitionLocked_" + family), "Tier II opens", "how Tier II opens: " + family)
		_check_eq(_text(ui, "AmbitionHint_" + family), P19Text.region_hint(family, view), "the region hint: " + family)
		hints[_text(ui, "AmbitionHint_" + family)] = true
	_check_eq(hints.size(), 4, "four distinct region hints")
	_check(_visible(ui, "AmbitionDecline") and not _disabled(ui, "AmbitionDecline"), "an explicit No Ambition")
	# Cards and the Seal are refused until the Ambition is decided.
	var offer := controller.get_offer_view()
	_check(not controller.choose_card(offer["token"], _ids(offer)[0]), "a card before the Ambition is refused")
	_check(not controller.reroll_offer(offer["token"]), "a reroll before the Ambition is refused")
	_check(not controller.can_seal() and not controller.seal(controller.get_seal_token()), "a Seal before the Ambition is refused")
	_check_eq(_sub_files(dir, "normal"), 1, "refused commands write nothing")
	# Inspect town; Choose Ambition on Overview brings it back.
	await _tap_amb(ui, "AmbitionInspect")
	_check(not _visible(ui, "AmbitionOverlay") and _visible(ui, "AmbitionOpen") and not _disabled(ui, "AmbitionOpen"), "Inspect town hides the choice; Overview offers it again")
	_check(_visible(ui, "CardOpen") and _disabled(ui, "CardOpen"), "the card waits for the Ambition")
	_check_has(_text(ui, "MilestoneWaiting"), "Ambition", "the milestone card says why")
	_check(_disabled(ui, "SealButton"), "the Seal is still off")
	await _tap_node(ui, "AmbitionOpen")
	_check(_visible(ui, "AmbitionOverlay"), "Choose Ambition reopens the choice")
	# Cancel keeps the choice open.
	await _tap_amb(ui, "AmbitionChoose_thriving_1")
	_check(_visible(ui, "ConfirmOverlay"), "a choice asks first")
	_check_has(_text(ui, "ConfirmLabel"), "cannot be changed", "the choice is irrevocable")
	_check_has(_text(ui, "ConfirmLabel"), "+1 LP", "the confirmation names the reward")
	await _tap_node(ui, "ConfirmCancel")
	_check(controller.has_pending_ambition() and _sub_files(dir, "normal") == 1, "cancel decides nothing")
	# A cold reopen while the Ambition is open: the same choice and token.
	var pending := _ambition_json(view)
	var token: Dictionary = view["token"]
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	controller = _p19(ui)
	_check(controller.has_pending_ambition(), "the Ambition is still open after a cold reopen")
	_check_eq(_ambition_json(controller.get_ambition_view()), pending, "the same open choice and token after a cold reopen")
	_check_eq(_sub_files(dir, "normal"), 1, "reopening writes nothing")
	await _begin(ui)
	_check(_visible(ui, "AmbitionOverlay"), "the choice opens again")
	_check(await _choose_via_ui(ui, "thriving", 1), "choose Thriving population I through the dialog")
	_check_eq(_sub_files(dir, "normal"), 2, "the decision was saved before it was shown")
	_check_has(_text(ui, "AmbitionResult"), "Ambition chosen: Thriving population I", "the decision is shown on the Ambition card")
	_check(not _visible(ui, "AmbitionOverlay") and _visible(ui, "CardOverlay"), "the first card follows the Ambition")
	_check(not controller.choose_ambition(token, "trade", 1) and not controller.decline_ambition(token), "irrevocable: the old token is refused")
	_check_eq(_sub_files(dir, "normal"), 2, "refused decisions write nothing")
	var chosen := controller.get_ambition_view()
	var first := controller.get_offer_view()
	_check(await _claim_via_ui(ui, _ids(first)[0]), "claim the first card")
	await _tap_node(ui, "NavOverview")
	_check_eq(_text(ui, "AmbitionCardTitle"), "Thriving population I", "the goal on Overview")
	_check_eq(_text(ui, "AmbitionTarget"), str(chosen["text"]), "its exact target")
	_check_eq(_text(ui, "AmbitionProgress"), P19Text.progress_line(controller.get_ambition_view()), "its derived progress")
	_check(not _visible(ui, "AmbitionOpen"), "no second choice")
	_check(not _disabled(ui, "SealButton"), "the Seal once the Ambition and the card are decided")
	_check(await _seal_via_ui(ui), "seal March 1250")
	var after := controller.get_ambition_view()
	_check_eq(int(after["progress"]["months"]), 1, "one survived month counted")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardReport")
	else:
		await _tap_node(ui, "LastMonth")
	_check(_visible(ui, "ReportOverlay"), "the report opens")
	_check_eq(_text(ui, "ReportAmbitionRow_text"), P19Text.report_line(controller.get_last_outcome()["ambition"], after), "the report names the Ambition progress")
	await _tap_node(ui, "ReportClose")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check_eq(_text(ui, "AmbitionProgress"), P19Text.progress_line(after), "progress after the Seal")
	await _tap_node(ui, "NavChronicle")
	_check(_visible(ui, "ChronicleAmbition"), "the Ambition in the Chronicle")
	var timeline := controller.get_ambition_timeline()
	_check_eq(timeline.size(), 1, "one counted month")
	if timeline.size() == 1:
		_check_has(_text(ui, "ChronicleAmbitionList"), P19Text.timeline_line(timeline[0], controller.get_chronicle()[0], after), "the month in the Chronicle")
	# Stage C: Debug offers the P19 replay next to the P18 one (not run here).
	await _tap_node(ui, "NavDebug")
	_check(_visible(ui, "P19ReplayCard") and _visible(ui, "P19ReplayRun"), "Debug offers the P19 replay")
	_check_eq(_text(ui, "P19ReplayStatus"), "P19 ambitions replay: not run", "the P19 replay is not run until asked")
	_check(_visible(ui, "P18ReplayCard"), "Debug keeps the P18 replay")
	# Abandoning names the Ambition it forfeits (cancelled here).
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "RestartScenario")
	_check(_visible(ui, "ConfirmOverlay"), "abandoning asks first")
	_check_has(_text(ui, "ConfirmLabel"), "forfeits Thriving population I", "abandoning forfeits the Ambition")
	await _tap_node(ui, "ConfirmCancel")
	_check_eq(int(controller.get_run()["serial"]), 1, "cancel keeps the run")
	# A cold reopen after the decision: the same Ambition, no choice again.
	var decided := _ambition_json(controller.get_ambition_view())
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	controller = _p19(ui)
	_check_eq(_ambition_json(controller.get_ambition_view()), decided, "the same decision and progress after a cold reopen")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "AmbitionOverlay") and _text(ui, "AmbitionCardTitle") == "Thriving population I", "no choice after the decision")
	_check_eq(_sub_files(dir, "records") + _sub_files(dir, "profile"), 0, "no record or award while the run is active")
	await _unmount(ui)


## An ended run's award (score LP + Ambition LP) is shown from the saved
## award, once; a cold reopen shows the same and writes nothing.
func _reward_p19() -> void:
	var dir := _fresh_dir("p19_reward")
	var ended := _p19_terminal(1, "thriving", 1, P19A.all_tier_one())
	if ended.is_empty():
		_check(false, "an overthrown P19 run could be built")
		return
	_check(ended[2], "the genuine run completed Thriving population I before its overthrow")
	_check(_p19_write(dir + "/normal", ended[0], ended[1]), "the terminal P19 slot is saved")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p19(ui)
	_check(controller != null and controller.is_terminal(), "the ended run opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_final_state(), "saved", "record and award saved on open")
	var award := controller.get_award()
	var lp := P19Legacy.award_lp(int(ended[0].total)) + (1 if ended[2] else 0)
	_check_eq([int(award.get("lp", -1)), int(award.get("ambition_lp", -1))], [lp, 1 if ended[2] else 0], "floor(score / 100) + 1 LP")
	_check(_visible(ui, "RunEndCard"), "the run end")
	var line := P19Text.award_line(award, controller.get_ambition_view(), controller.get_award_preview(), "saved", int(controller.get_profile_view()["balance"]))
	_check_eq(_text(ui, "RunRecord"), line, "the final result shows the award breakdown")
	_check_has(line, "+ 1 LP for Thriving population I", "the Ambition reward is named")
	_check_has(line, "Tier II of Thriving population is now open", "the unlock is named")
	var files := [_sub_files(dir, "records"), _sub_files(dir, "profile")]
	_check_eq(files, [1, 1], "one record and one award")
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	controller = _p19(ui)
	_check_eq(_text(ui, "RunRecord"), line, "the same result after a cold reopen")
	_check_eq([_sub_files(dir, "records"), _sub_files(dir, "profile")], files, "no duplicate record or award")
	_check_eq(int(controller.get_profile_view()["balance"]), lp, "the reward counts once")
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_legacy")
	_check_eq(_text(ui, "AmbitionUnlock_thriving"), P19Text.tier_status("thriving", 2), "Tier II open on the Legacy screen")
	_check_eq(_text(ui, "AmbitionUnlock_trade"), P19Text.tier_status("trade", 1), "the other goals keep Tier I")
	_check_eq(_text(ui, "LegacyRun"), P19Text.last_run_line(award), "the last run's award breakdown")
	_check_eq([_sub_files(dir, "records"), _sub_files(dir, "profile")], files, "the Legacy screen writes nothing")
	await _tap_menu(ui, "LegacyPlay")
	controller = _p19(ui)
	_check(controller != null and not controller.is_terminal() and int(controller.get_run()["serial"]) == 2, "the next settlement")
	if controller != null:
		await _begin(ui)
		_check(_visible(ui, "AmbitionOverlay"), "the next run chooses again")
		_check(_visible(ui, "AmbitionChoose_thriving_1") and _visible(ui, "AmbitionChoose_thriving_2") and not _visible(ui, "AmbitionChoose_thriving_3"),
			"Tier II offered, Tier III locked")
		_check(not _visible(ui, "AmbitionChoose_trade_2"), "other goals keep Tier I only")
		var option: Dictionary = controller.get_ambition_view()["options"][0]
		_check_eq(_text(ui, "AmbitionTier_thriving_2"), P19Text.tier_text(option["tiers"][1], false), "Tier II's exact target and +2 LP")
	await _unmount(ui)


func _trial_p19() -> void:
	var dir := _fresh_dir("p19_trial")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_ambition_trial")
	var controller := _p19(ui)
	_check(controller != null and controller.is_trial() and controller.is_practice(), "the Ambition Trial opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/ambition_trial", "separate practice slot")
	_check_eq(int(controller.get_run()["serial"]), P19C.TRIAL_SERIAL, "fixed run number")
	controller.set_view_check(true)
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "TrialCard") and _visible(ui, "TrialRestart"), "the Trial goal and Restart on Overview")
	_check_eq(_text(ui, "TrialProgress"), P19Text.trial_short(controller.get_trial_view(), controller.get_ambition_view()), "the Trial goal line")
	await _begin(ui)
	_check(_visible(ui, "AmbitionOverlay"), "Begin opens the Ambition choice")
	_check_eq(_text(ui, "AmbitionModalKicker"), "Practice · Tier I", "practice, Tier I")
	_check(_visible(ui, "AmbitionSuggested_thriving") and not _visible(ui, "AmbitionSuggested_trade"), "only the tuned goal is marked as suggested")
	for family in P19A.FAMILIES:
		_check(_visible(ui, "AmbitionChoose_%s_1" % family) and not _visible(ui, "AmbitionChoose_%s_2" % family), "Tier I only in the Trial: " + family)
		_check_eq(_text(ui, "AmbitionLocked_" + family), "The Trial offers Tier I only.", "no Trial unlocks: " + family)
	var first := _ids(controller.get_offer_view())
	# An untuned goal: no suggested route, plan or card is promised.
	await _tap_amb(ui, "AmbitionChoose_trade_1")
	_check_has(_text(ui, "ConfirmLabel"), "Practice only", "the practice confirmation")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq(controller.get_trial_view()["family"], "trade", "Profitable net trade I chosen")
	_check(_visible(ui, "CardOverlay") and _visible(ui, "CardRestart"), "the card choice with Restart challenge")
	_check(not _visible(ui, "CardGuide"), "no suggested card for an untuned goal")
	await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check_has(_text(ui, "TrialGuide"), "No suggested route", "an untuned goal is not promised a route")
	_check(_disabled(ui, "TrialSuggestedPlan"), "the suggested plan only for the tuned goal")
	await _tap_node(ui, "CardOpen")
	_check(await _tap_card(ui, "CardRestart"), "Restart from the card dialog")
	_check(_visible(ui, "ConfirmOverlay"), "the restart asks first")
	_check_has(_text(ui, "ConfirmLabel"), "Restart the Ambition Trial", "the Trial restart question")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check(controller.has_pending_ambition(), "the Ambition is open again after the restart")
	_check_eq(_ids(controller.get_offer_view()), first, "the same opening hand after the restart")
	# The tuned route through the pages.
	await _begin(ui)
	_check(await _choose_via_ui(ui, "thriving", 1), "choose Thriving population I")
	var route := PackedStringArray()
	var seals := 0
	while controller.get_trial_view()["status"] == "active" and seals < 40:
		var guard := 0
		while controller.has_pending_offer() and guard < 12:
			guard += 1
			var hint := controller.get_trial_card_hint()
			var view := controller.get_offer_view()
			var pick := _p19_pick(view, str(hint.get("card", "")))
			if not str(hint.get("card", "")).is_empty():
				_check_has(_text(ui, "CardGuide"), str(hint["label"]), "the dialog names the suggested card")
			route.append("%d:%s" % [int(view["threshold"]), pick])
			if not await _claim_via_ui(ui, pick):
				_check(false, "Trial card %s" % pick)
				break
		if controller.has_pending_offer() or controller.get_trial_view()["status"] != "active":
			break
		await _tap_node(ui, "NavOverview")
		_check_eq(_text(ui, "TrialProgress"), P19Text.trial_short(controller.get_trial_view(), controller.get_ambition_view()), "live Trial progress")
		await _tap_node(ui, "TrialSuggestedPlan")
		if not await _seal_via_ui(ui):
			_check(false, "Trial Seal %d" % (seals + 1))
			break
		seals += 1
	print("test_p19_ui_flow Ambition Trial route: seals=%d " % seals, " ".join(route), " -> ", JSON.stringify(controller.get_trial_view()))
	_check_eq(controller.get_trial_view()["status"], "complete", "the Ambition Trial completes through the pages")
	_check(_disabled(ui, "SealButton"), "no Seal after completion")
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "TrialEnd") and _text(ui, "TrialEnd") == P19Text.trial_end(controller.get_trial_view()), "the Trial says it is complete")
	_check(_visible(ui, "AmbitionSecured"), "secured on Overview")
	_check(controller.get_award().is_empty() and controller.get_award_preview() == -1, "no Legacy Points")
	for sub in ["normal", "records", "profile", "trial_records", "trial_profile"]:
		_check_eq(_sub_files(dir, sub), 0, "practice writes nothing in " + sub)
	_check_eq(controller.get_view_stats()["mutated"], 0, "the practice pages never mutate shared view copies")
	# Restart after completion; No Ambition ends the attempt as failed.
	await _tap_node(ui, "TrialRestart")
	_check(_visible(ui, "ConfirmOverlay"), "the Overview restart asks first")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check(controller.has_pending_ambition(), "the choice is open again")
	await _begin(ui)
	await _tap_amb(ui, "AmbitionDecline")
	_check_has(_text(ui, "ConfirmLabel"), "failed", "No Ambition fails the Trial")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	_check_eq(controller.get_trial_view()["status"], "failed", "a Trial without an Ambition cannot be completed")
	_check_has(_text(ui, "TrialProgress"), "No Ambition", "the failure is explained")
	_check(_disabled(ui, "SealButton"), "a failed Trial stops the Seal")
	var profile := P19ProfileScript.new(dir + "/profile", "normal")
	_check(profile.reload() and profile.balance() == 0, "the P19 profile is untouched by practice")
	await _unmount(ui)


## The Ambition dialog at a target size: inside the safe area, never clipped
## sideways, every Tier I choice and No Ambition a reachable touch target,
## the confirmation reachable, the Ambition card fitting the page.
func _layout_p19(view: Vector2, scale: float, insets: Vector4) -> void:
	var label := "%dx%d x%s" % [int(view.x), int(view.y), str(scale)]
	var dir := _fresh_dir("p19_layout")
	var ui = await _launch_p11(dir, view, scale, insets)
	await _tap_menu(ui, "Home_normal")
	await _begin(ui)
	_check(_visible(ui, "AmbitionOverlay"), label + ": the Ambition choice")
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	var dialog := _node(ui, "AmbitionDialog") as Control
	_check(dialog != null and safe.encloses(dialog.get_global_rect()), "%s: the dialog inside the safe area (%s in %s)" % [label, dialog.get_global_rect() if dialog != null else Rect2(), safe])
	var scroll := _node(ui, "AmbitionScroll") as ScrollContainer
	var grid := _node(ui, "AmbitionGrid") as Control
	_check(scroll != null and grid != null and grid.get_combined_minimum_size().x <= scroll.size.x + 1, label + ": the goals are never clipped sideways")
	for target in ["AmbitionChoose_thriving_1", "AmbitionChoose_local_1", "AmbitionChoose_trade_1", "AmbitionChoose_specialization_1", "AmbitionDecline", "AmbitionInspect"]:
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
	await _tap_amb(ui, "AmbitionChoose_thriving_1")
	var ok := _node(ui, "ConfirmOk") as Control
	_check(ok != null and ok.is_visible_in_tree() and safe.encloses(ok.get_global_rect()), label + ": the confirmation is reachable")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	if _visible(ui, "CardOverlay"):
		await _tap_card(ui, "CardInspect")
	await _tap_node(ui, "NavOverview")
	var page := _node(ui, "Scroll") as ScrollContainer
	var card := _node(ui, "AmbitionCard") as Control
	_check(page != null and card != null and card.is_visible_in_tree() and card.get_combined_minimum_size().x <= page.size.x + 1, label + ": the Ambition card fits the page")
	await _unmount(ui)
