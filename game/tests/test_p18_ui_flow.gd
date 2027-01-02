extends "res://tests/test_p16_ui_flow.gd"
## Mount the configured P18 player scene with only the save location,
## storage, route handler and viewport injected; the same paired touch and
## emulated mouse stream as the P4-P16 suites. Checks the P18 menus (Normal,
## Legacy with seven talents, one consolidated Challenges list with the
## Charter Year first and Timber Road second, an Archive with P16 Normal
## first), the routes to P16 Normal and Timber Road (their own scene and
## saves) and Back to P18, P18 Normal through the pages (region reveal
## first, then the card choice; no Action point, Projects or scholars; the
## Seal off while a card waits; reroll and choice through the confirmation;
## the same hand after cold reopens; the Town page; the report and Chronicle
## rows), and the Charter Year route played through the pages (fixed run
## number, the same hands after a restart, no record and no LP). Every
## displayed number is the controller's.
const P18C := preload("res://app/p18_month_controller.gd")
const P18Text := preload("res://ui/p18_feedback.gd")
const P18ProfileScript := preload("res://app/p18_profile.gd")
const P18Cards := preload("res://domain/p18_cards.gd")
const P18_SCENE := "res://ui/p18_main.tscn"
const P17_SCENE := "res://ui/p17_main.tscn"
const P18_CHALLENGE_IDS := ["guild_charter", "charter", "geography", "research", "production", "trade", "harvest", "legacy", "scoring", "governance", "compound",
	"crisis", "winter", "heating", "construction"]
const P18_ARCHIVED := ["p17", "p16", "p15", "p14", "p13", "p12", "p11", "p10", "p9", "p8", "p7", "p6", "p5"]
## The Charter Year route's card policy: the first of these in each hand,
## else the hand's first card (catalogue order).
const CHARTER_PREFER := ["cottages", "farm", "granary"]


func _run() -> void:
	_suite = "test_p18_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p21_main.tscn", "player entry is P21; P18 retained and mounted directly")
	for scene in [P17_SCENE, P16_SCENE, P15_SCENE, P14_SCENE, P13_SCENE, P12_SCENE, P11_SCENE, P10_SCENE, P9_SCENE, P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _menus_p18()
	await _routes_p18()
	await _normal_p18()
	await _charter_p18()
	_finish()


func _mounted_scene() -> String:
	return P18_SCENE


func _p18(ui) -> P18C:
	return ui.get_controller() as P18C


func _p18_files(dir: String) -> int:
	var count := 0
	for sub in ["normal", "charter", "profile", "records", "charter_profile", "charter_records"]:
		if DirAccess.dir_exists_absolute(dir + "/" + sub):
			count += DirAccess.get_files_at(dir + "/" + sub).size()
	return count


func _sub_files(dir: String, sub: String) -> int:
	return DirAccess.get_files_at(dir + "/" + sub).size() if DirAccess.dir_exists_absolute(dir + "/" + sub) else 0


func _ids(view: Dictionary) -> Array:
	var out := []
	for face in view.get("cards", []):
		out.append(face["id"])
	return out


func _hand(view: Dictionary) -> String:
	var copy := view.duplicate(true)
	copy.erase("blocker")
	return JSON.stringify(copy, "", true)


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
	var controller := _p18(ui)
	var view := controller.get_offer_view()
	var at := _ids(view).find(card_id)
	if at < 0 or not _visible(ui, "CardOverlay"):
		return false
	await _tap_card(ui, "CardChoose_%d" % at)
	_check(_visible(ui, "ConfirmOverlay"), "a claim asks for confirmation")
	_check_has(_text(ui, "ConfirmLabel"), "cannot be undone", "the claim is irreversible")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	var history: Array = controller.get_cards_view()["history"]
	return not history.is_empty() and history.back()["id"] == card_id and int(history.back()["index"]) == int(view["index"])


func _pick(view: Dictionary, prefer: Array) -> String:
	var ids := _ids(view)
	for id in prefer:
		if ids.has(id):
			return str(id)
	return str(ids[0])


func _menus_p18() -> void:
	var dir := _fresh_dir("p18_menus")
	var ui = await _launch_p11(dir)
	_check_eq(ui.current_view(), "home", "the top menu")
	_check_eq([_text(ui, "Home_normal"), _text(ui, "Home_legacy"), _text(ui, "Home_challenges"), _text(ui, "Home_archive")],
		["Normal", "Legacy", "Challenges", "Archive"], "four clear choices")
	_check_has(_text(ui, "HomeLegacy"), "Legacy: 0 LP", "a fresh P18 profile has 0 LP")
	await _tap_menu(ui, "Home_challenges")
	var titles := []
	for id in P18_CHALLENGE_IDS:
		_check(_node(ui, "Challenge_" + id) != null, "challenge listed: " + id)
		titles.append(_text(ui, "Challenge_" + id))
	_check_eq(titles.slice(0, 3), ["Guild Charter", "Charter Year", "Timber Road"], "one consolidated list, Guild Charter first")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_archive")
	for id in P18_ARCHIVED:
		_check(_node(ui, "Archive_" + id) != null, "archived Normal listed: " + id)
	_check_eq(_text(ui, "Archive_p17"), "Milestone Cards Normal", "P17 Normal is the first archived settlement")
	await _tap_menu(ui, "MenuBack")
	await _tap_menu(ui, "Home_legacy")
	_check_eq([_text(ui, "LegacyBalance"), _text(ui, "LegacyPlay")], ["0 LP", "Start first settlement"], "the P18 profile starts fresh")
	for talent in ["food", "wood", "stone", "preparedness", "pace", "rerolls", "fortune"]:
		_check(_node(ui, "Talent_" + talent) != null, "talent shown: " + talent)
	_check_eq([_text(ui, "TalentName_pace"), _text(ui, "TalentName_rerolls"), _text(ui, "TalentName_fortune")],
		["Swift counsel", "Second survey", "Fortune's favour"], "the three Progression talents")
	_check_eq(_text(ui, "Buy_pace"), "Buy rank 1 · 5 LP", "rank and price")
	_check(_disabled(ui, "Buy_pace"), "nothing to spend yet")
	_check_eq(_p18_files(dir), 0, "menus and the Legacy screen create no run and write nothing")
	await _unmount(ui)


func _mount_routed_p18(scene_path: String, key: String, view: String, dir: String):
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
	LegacyRoute.offer(self, scene_path, key, P18_SCENE, view)
	viewport.add_child(ui)
	await _frames(4)
	return ui


func _routes_p18() -> void:
	var dir := _fresh_dir("p18_routes")
	var ui = await _launch_p11(dir)
	var cases := [["Home_archive", "Archive_p17", P17_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_charter", P17_SCENE, "charter", "challenges"], ["Home_archive", "Archive_p16", P16_SCENE, "normal", "archive"], ["Home_challenges", "Challenge_geography", P16_SCENE, "geography", "challenges"],
		["Home_archive", "Archive_p15", P15_SCENE, "normal", "archive"]]
	for entry in cases:
		await _tap_menu(ui, entry[0])
		var before := _routes.size()
		await _tap_menu(ui, entry[1])
		_check_eq(_routes.size(), before + 1, entry[1] + " leaves for its own scene")
		if _routes.size() == before + 1:
			var route: Array = _routes.back()
			_check_eq([route[0], route[1].key, route[1].back, route[1].view], [entry[2], entry[3], P18_SCENE, entry[4]], entry[1] + " route")
		ui.go_back()
		await _frames(2)
	_check_eq(_p18_files(dir), 0, "leaving for an earlier scene writes nothing here")
	await _unmount(ui)
	# P16 Normal opens directly in the P16 scene, saves and rules; Back returns to P18.
	var save := _fresh_dir("p18_route_p16")
	var old = await _mount_routed_p18(P16_SCENE, "normal", "archive", save)
	var controller = old.get_controller()
	_check(controller != null and controller is P16 and not controller is P18C, "P16 Normal opens under the P16 rules")
	if controller != null:
		_check_eq(controller.get_directory(), save + "/normal", "its own unchanged save")
		_check(_node(old, "CardOverlay") == null and _node(old, "MilestoneCard") == null, "the P16 scene has no cards")
		_check(_visible(old, "APChip") or _node(old, "APChip") != null, "the P16 scene keeps its action point")
		await _tap_node(old, "NavOverview")
		await _tap_node(old, "RegionBegin")
		_check(await _seal_via_ui(old), "the P16 settlement can be played")
		var before := _routes.size()
		await _tap_node(old, "Scenarios")
		_check_eq(_routes.size(), before + 1, "Back from P16 Normal returns to the P18 menu")
		if _routes.size() == before + 1:
			_check_eq([_routes.back()[0], _routes.back()[1].view], [P18_SCENE, "archive"], "to the archive")
	_check(not DirAccess.dir_exists_absolute(save + "/cards"), "P16 writes only its own directories")
	await _unmount(old)


func _normal_p18() -> void:
	var dir := _fresh_dir("p18_normal")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	var controller := _p18(ui)
	_check(controller != null and controller.get_p18_key() == "normal" and not controller.is_practice(), "P18 Normal opens")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/normal", "its own slot")
	_check_eq(_sub_files(dir, "normal"), 1, "the opening (region and hand) is written before the reveal is shown")
	await _tap_node(ui, "NavOverview")
	_check(_visible(ui, "RegionCard") and _visible(ui, "RegionBegin"), "the region reveal first")
	_check(not _visible(ui, "CardOverlay"), "no card choice before Begin")
	_check(_disabled(ui, "SealButton"), "no Seal before Begin")
	_check(not _visible(ui, "APChip") and _visible(ui, "CardsChip"), "no Action point; the Cards chip")
	_check_eq(_text(ui, "HeaderCards"), "Choose", "the chip says a card waits")
	_check(not _visible(ui, "ProjectsSummaryCard"), "no Projects summary")
	_check_eq(_text(ui, "NavProjects"), "Town", "Projects becomes Town")
	_check(not _visible(ui, "RestartScenario") or _disabled(ui, "RestartScenario"), "no abandonment before the first Seal")
	var first := controller.get_offer_view()
	# Leaving before Begin and reopening shows the same hand.
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	controller = _p18(ui)
	_check_eq(_hand(controller.get_offer_view()), _hand(first), "the same opening hand after leaving (no free reroll)")
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "RegionBegin")
	_check(_visible(ui, "CardOverlay"), "Begin opens the card choice")
	var view := controller.get_offer_view()
	_check_eq(_text(ui, "CardTitle"), P18Text.offer_title(view), "the milestone")
	for i in 3:
		var face: Dictionary = view["cards"][i]
		_check_eq(_text(ui, "CardName_%d" % i), str(face["label"]), "card %d name" % i)
		_check(_text(ui, "CardTier_%d" % i).to_lower().begins_with(str(face["tier_label"]).to_lower()), "card %d tier ribbon" % i)
		_check_eq(_text(ui, "CardText_%d" % i), str(face["text"]), "card %d effect line" % i)
		_check(_visible(ui, "CardChoose_%d" % i) and not _disabled(ui, "CardChoose_%d" % i), "card %d can be chosen" % i)
		_check_eq(_visible(ui, "CardRegion_%d" % i), bool(face["region_favoured"]), "card %d region marker" % i)
	_check_eq(_text(ui, "CardRerollNote"), P18Text.reroll_line(view), "the rerolls left")
	_check(_disabled(ui, "SealButton"), "the Seal stays off while the card waits")
	# Reroll through the confirmation.
	await _tap_card(ui, "CardReroll")
	_check(_visible(ui, "ConfirmOverlay"), "a reroll asks first")
	await _tap_node(ui, "ConfirmOk")
	await _frames(2)
	var rolled := controller.get_offer_view()
	_check_eq(int(rolled["rerolls"]), int(view["rerolls"]) - 1, "one reroll spent")
	_check_eq(int(rolled["hand"]), 1, "the second hand is shown")
	_check_eq(_text(ui, "CardName_0"), str(rolled["cards"][0]["label"]), "the new hand on screen")
	_check_eq(_sub_files(dir, "normal"), 2, "the reroll was saved before it was shown")
	# Inspect the town, then come back to the card.
	await _tap_card(ui, "CardInspect")
	_check(not _visible(ui, "CardOverlay") and _visible(ui, "CardOpen"), "Inspect town hides the choice; Overview offers it again")
	_check(_disabled(ui, "SealButton"), "the Seal is still off")
	_check_has(_text(ui, "SealHint"), "Claim", "the Seal says why")
	# Cold reopen after the reroll: the rerolled hand, the spent reroll.
	await _unmount(ui)
	ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_normal")
	controller = _p18(ui)
	_check_eq(_hand(controller.get_offer_view()), _hand(rolled), "the rerolled hand after a cold reopen")
	await _tap_node(ui, "NavOverview")
	await _tap_node(ui, "RegionBegin")
	var pick: String = _ids(rolled)[0]
	var before := controller.get_cards_view()
	_check(await _claim_via_ui(ui, pick), "claim " + pick + " through the dialog")
	_check(not _visible(ui, "CardOverlay"), "the choice closes")
	_check_has(_text(ui, "MilestoneResult"), "Claimed", "the result is shown at once")
	_check(not _disabled(ui, "SealButton"), "the Seal is available once the card is claimed")
	var after := controller.get_cards_view()
	_check_eq(int(after["claimed"]), 1, "one card")
	_check(JSON.stringify(after["buildings"]) != JSON.stringify(before["buildings"]) or int(after["housing_units"]) != int(before["housing_units"])
		or (after["technologies"] as Array).size() > 0 or int(after["rerolls"]) != int(before["rerolls"]) or P18Cards.card(pick)["type"] == "fortune",
		"the card took effect at once")
	await _tap_node(ui, "NavProjects")
	_check(_visible(ui, "TownCard"), "the Town page")
	_check(not _visible(ui, "CatalogueCard") and not _visible(ui, "ResearchCard") and not _visible(ui, "APCard"), "no catalogue, research or action point")
	_check_eq(_text(ui, "TownBuilding_farm"), P18Text.building_line("farm", int(after["buildings"]["farm"])), "building counts")
	await _tap_node(ui, "NavPeople")
	_check(not _visible(ui, "PeopleProjectsCard") and not _visible(ui, "ScholarCard"), "no project workers or scholars")
	# Seal; play until a milestone card waits after a Seal.
	_check(await _seal_via_ui(ui), "seal March 1250")
	_check_eq(controller.get_run()["months"], 1, "one month sealed")
	var guard := 0
	while not controller.has_pending_offer() and guard < 8 and not controller.is_terminal():
		guard += 1
		_check(await _seal_via_ui(ui), "seal month %d" % (guard + 1))
	if controller.has_pending_offer():
		_check(_visible(ui, "CardOverlay"), "the milestone card opens after the Seal")
		_check(_disabled(ui, "SealButton"), "no Seal while it waits")
		await _tap_card(ui, "CardReport")
		_check(_visible(ui, "ReportOverlay"), "the report can be read first")
		_check(_node(ui, "ReportMilestones_text") != null or _node(ui, "ReportMilestones") != null, "the report names the milestone")
		await _tap_node(ui, "ReportClose")
		var report := JSON.stringify(controller.get_last_outcome()["record"], "", true)
		var waiting := controller.get_offer_view()
		await _unmount(ui)
		ui = await _launch_p11(dir)
		await _tap_menu(ui, "Home_normal")
		controller = _p18(ui)
		_check_eq(_hand(controller.get_offer_view()), _hand(waiting), "the same milestone hand after a cold reopen")
		_check(_visible(ui, "CardOverlay"), "it opens again (no reveal after the first Seal)")
		_check(await _claim_via_ui(ui, _ids(waiting)[0]), "claim the milestone card")
		_check_eq(JSON.stringify(controller.get_last_outcome()["record"], "", true), report, "the sealed report is unchanged by the card")
		await _unmount(ui)
		ui = await _launch_p11(dir)
		await _tap_menu(ui, "Home_normal")
		controller = _p18(ui)
		_check_eq(JSON.stringify(controller.get_last_outcome().get("record", {}), "", true), report, "the last Seal's report after a cold reopen")
		await _tap_node(ui, "NavChronicle")
		_check_has(_text(ui, "ChronicleCardsList"), str(controller.get_cards_view()["history"][0]["label"]), "the Chronicle lists the claimed cards")
	else:
		_check(false, "a milestone was reached within 9 months of the default plan")
	_check_eq(_sub_files(dir, "records") + _sub_files(dir, "profile"), 0, "no record or award while the run is active")
	await _unmount(ui)


## The Charter Year route: the policy CHARTER_PREFER, the default plan with
## idle adults moved to food when the forecast is short. The route is fixed
## (fixed run number); whether it completes is for the orchestrator's run.
func _charter_p18() -> void:
	var dir := _fresh_dir("p18_guild")
	var ui = await _launch_p11(dir)
	await _tap_menu(ui, "Home_challenges")
	await _tap_menu(ui, "Challenge_guild_charter")
	var controller := _p18(ui)
	_check(controller != null and controller.is_charter() and controller.is_practice(), "Guild Charter opens in this scene")
	if controller == null:
		await _unmount(ui)
		return
	_check_eq(controller.get_directory(), dir + "/guild_charter", "separate practice slot")
	_check_eq(int(controller.get_run()["serial"]), P18C.CHARTER_SERIAL, "fixed run number")
	_check_eq(controller.get_charter_view()["open_month"],26,"real prepared start")
	_check_eq(controller._p18_tx.guild_checkpoint_uses,1,"actual fresh entry used packaged checkpoint")
	controller.set_view_check(true)
	ui._refresh()
	var first := controller.get_offer_view()
	_check(_visible(ui,"CardRestart"), "practice restart visible with an active offer")
	_check_has(_text(ui,"CardGuide"),"Granary","guided first hand names Granary")
	_check(await _tap_card(ui,"CardRestart"), "tap restart from pending offer")
	_check(_visible(ui,"ConfirmOverlay"), "restart asks confirmation")
	_check_has(_text(ui,"ConfirmLabel"),"April 1252","prepared checkpoint described")
	await _tap_node(ui,"ConfirmCancel")
	_check_eq(controller.get_offer_view()["token"],first["token"],"cancel leaves offer and token unchanged")
	_check_eq(controller._p18_tx.guild_checkpoint_uses,1,"cancel does not prepare a new fixture")
	_check(await _tap_card(ui,"CardReroll"),"deviate with reroll")
	await _tap_node(ui,"ConfirmOk")
	var rolled := controller.get_offer_view()
	_check_eq(rolled["hand"],1,"practice rerolled")
	_check(await _tap_card(ui,"CardRestart"),"restart even after reroll")
	_check(_visible(ui,"ConfirmOverlay"),"rerolled hand restart confirmation")
	await _tap_node(ui,"ConfirmOk")
	_check_eq(_ids(controller.get_offer_view()),_ids(first),"actual modal restart restores first hand")
	_check_eq(controller.get_charter_view()["open_month"],26,"restart restores prepared month")
	_check_eq(controller._p18_tx.guild_checkpoint_uses,2,"card modal restart used packaged checkpoint")
	_check(not controller.choose_card(rolled["token"],_ids(rolled)[0]),"stale reroll token refused")
	_check(await _claim_via_ui(ui,"market"),"deliberate alternative retains flexible choices")
	await _tap_node(ui,"NavOverview")
	_check(_visible(ui,"GuildRestart"),"restart visible during active planning")
	_check_has(_text(ui,"CharterGuide"),"route","deviation feedback visible")
	_check(await _tap_node(ui,"GuildRestart"),"restart from active Overview")
	_check(_visible(ui,"ConfirmOverlay"),"Overview restart confirmation")
	await _tap_node(ui,"ConfirmOk")
	_check_eq(_ids(controller.get_offer_view()),_ids(first),"Overview restart restores same offer")
	_check_eq(controller.get_charter_view()["agriculture"],3,"restart restores affinity")
	_check_eq(controller._p18_tx.guild_checkpoint_uses,3,"Overview restart used packaged checkpoint")
	_check_eq(controller.get_view_stats()["mutated"],0,"view refreshes never mutate shared copies")
	ui._refresh()
	var route := PackedStringArray()
	var chosen := ["granary","field_boundaries","farm","shelterbelts"]
	var index := 0
	var month := 0
	while controller.get_charter_view()["status"] == "active" and month < 15:
		while controller.has_pending_offer():
			var view := controller.get_offer_view()
			if index>=chosen.size():break
			var id: String = chosen[index]
			var guide := controller.get_charter_guide()
			_check_eq(guide.get("next",{}).get("card",""),id,"guide names actual route choice")
			_check_eq(guide.get("next",{}).get("threshold",0),view["threshold"],"guide names exact milestone")
			route.append("%d:%s<%s>" % [int(view["threshold"]), id, ",".join(PackedStringArray(_ids(view)))])
			if not await _claim_via_ui(ui, id):
				_check(false, "route claims %s" % id)
				break
			index+=1
		if controller.get_charter_view()["status"] != "active":break
		await _tap_node(ui,"NavOverview")
		_check(_visible(ui,"CharterCard") and _visible(ui,"SpecializationBadge"),"goal and identity shown")
		_check_eq(_text(ui,"CharterProgress"),P18Text.charter_short(controller.get_charter_view()),"live goal progress")
		await _tap_node(ui,"GuildSuggestedPlan")
		month += 1
		if not await _seal_via_ui(ui):
			_check(false,"route seals month %d" % month)
			break
	print("test_p18_ui_flow Guild Charter route: ", " ".join(route), " -> ", JSON.stringify(controller.get_charter_view()))
	_check_eq(controller.get_charter_view()["status"],"complete","Guild Charter completes via player UI")
	_check_eq(index,4,"four genuine choices")
	_check_eq(controller.get_view_stats()["mutated"],0,"full practice UI has no mutated view copies")
	_check(_disabled(ui,"SealButton"),"no Seal after completion")
	_check(controller.get_award().is_empty() and controller.get_award_preview() == -1,"no Legacy Points")
	for sub in ["normal","records","profile","charter_records","charter_profile"]:
		_check_eq(_sub_files(dir,sub),0,"practice writes nothing in "+sub)
	var profile := P18ProfileScript.new(dir + "/profile", "normal")
	_check(profile.reload() and profile.balance() == 0, "P18 profile untouched")
	await _unmount(ui)
