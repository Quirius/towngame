extends "res://tests/test_p8_ui_flow.gd"
## Mount the P9 player scene (since P10 the governance archive) with only the
## save location, storage and viewport injected. Same paired touch and emulated mouse stream as the
## P4-P8 suites; the P6 popup, guard and scroll helpers, the P7 political
## card and report checks and the P8 crisis card check are reused unchanged.
const P9 := preload("res://app/p9_month_controller.gd")
const Policy := preload("res://domain/p9_policy.gd")
const PolicySlot := preload("res://domain/p9_state.gd")
const PolicyFeedback := preload("res://ui/p9_feedback.gd")
const P9_SCENE := "res://ui/p9_main.tscn"
const GOVERNANCE_TAB := 5
const JUNE_1252 := 1252 * 12 + 5


func _run() -> void:
	_suite = "test_p9_ui_flow"
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p10_main.tscn", "player entry is P10; P9 retained")
	for scene in [P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE, "res://ui/p4_main.tscn"]:
		_check(ResourceLoader.exists(scene), "earlier scene retained: " + scene)
	await _play_normal_p9()
	await _play_governance_overthrow()
	await _play_governance_recovery()
	await _faults_p9()
	await _debug_p9()
	await _archive_roundtrips_p9()
	await _layout_p9(BASE, 1.0, Vector4.ZERO)
	await _layout_p9(DESKTOP_16_9, 1.0, Vector4.ZERO)
	await _layout_p9(POCO, POCO_SCALE, Vector4(48, 20, 60, 24))
	await _layout_p9(BASE, 1.0, Vector4(48, 20, 60, 24))
	_finish()


func _launch(dir: String, view: Vector2 = BASE, scale: float = 1.0, insets: Vector4 = Vector4.ZERO, io: StorageIO = null):
	var viewport := SubViewport.new()
	viewport.size = Vector2i(view)
	root.add_child(viewport)
	var scene: PackedScene = load(P9_SCENE)
	var ui = scene.instantiate()
	ui.setup(null, _on_quit_requested, scale, insets)
	ui.save_root = dir
	ui.storage_io = io
	ui.legacy_handler = _on_legacy
	ui.current_handler = _on_current
	viewport.add_child(ui)
	await _frames(4)
	_check(_visible(ui, "ScenarioSelector") and not _visible(ui, "SealButton"), "selector is the opening page")
	_check(ui.get_controller() == null, "the selector opens no save")
	return ui


func _p9(ui) -> P9:
	return ui.get_controller() as P9


## The Governance tab must show exactly the committed and planned stances,
## the exact next change, the exact effects and grievance of the current plan.
func _check_governance(ui, label: String) -> void:
	var controller := _p9(ui)
	_check_eq(ui.current_tab(), GOVERNANCE_TAB, label + ": Governance tab")
	_check(_visible(ui, "GovernancePage") and not _visible(ui, "SealButton") and not _visible(ui, "PoliticsCard"), label + ": Governance page only")
	var effects := controller.get_policy_effects()
	var forecast := controller.get_policy_forecast()
	for view in controller.get_policy_views():
		var family: String = view.family
		_check_eq(_text(ui, "PolicyStatus_" + family), PolicyFeedback.status_line(view), label + ": status " + family)
		_check_eq(_text(ui, "PolicyEffect_" + family), PolicyFeedback.effect_line(family, effects), label + ": exact effect " + family)
		if Policy.GRADED.has(family):
			_check_eq(_text(ui, "PolicyMood_" + family), PolicyFeedback.grievance_line(family, forecast[family]), label + ": grievance " + family)
		for option in view.options:
			var button := _node(ui, "Policy_%s_%s" % [family, option.id])
			_check_eq(button.get("selected"), option.id == view.planned, label + ": planned stance selected %s %s" % [family, option.id])
			_check_eq(_disabled(ui, "Policy_%s_%s" % [family, option.id]), not option.allowed, label + ": cooldown disables %s %s" % [family, option.id])
	_check_eq(_text(ui, "PolicyTarget"), PolicyFeedback.target_line(controller.get_political_breakdown()), label + ": target split")
	var changes := controller.policy_changes()
	_check_eq(_visible(ui, "PolicyCompare"), not changes.is_empty(), label + ": comparison only with a planned change")
	_check_eq(_disabled(ui, "RevertPolicies"), changes.is_empty(), label + ": revert only with a planned change")
	var text := "\n".join(PackedStringArray([_text(ui, "PolicyTarget"), _text(ui, "PolicyCompare"), _text(ui, "PolicyStatus_taxation"),
		_text(ui, "PolicyEffect_rationing"), _text(ui, "PolicyMood_taxation")])).to_lower()
	for word in ["roll", "rng", "seed", "draw", "stream", "random", "index"]:
		_check(RegEx.create_from_string("\\b" + word + "\\b").search(text) == null, label + ": no technical detail " + word)


## The popup's Policies card follows Politics and repeats the saved policy
## record; the political reasons keep hardship and grievance apart.
func _check_policy_report(ui) -> String:
	var controller := _p9(ui)
	var record := controller.get_last_policy()
	var shown := await _open_report(ui)
	_check(_visible(ui, "ReportPoliciesTitle"), "policy heading in the popup")
	_check_eq(_node(ui, "ReportBody").get_child(0).name, &"ReportPolitics", "politics heads the report")
	_check_eq(_node(ui, "ReportBody").get_child(1).name, &"ReportPolicies", "the sealed policies follow")
	_check_eq(_node(ui, "ReportBody").get_child(2).name, &"ReportCrises", "then the sealed month's crises")
	var view := controller.get_climate()
	var index: int = view.index if not view.is_empty() else record.index + 1
	for row in PolicyFeedback.report_rows(record, controller.get_last_policy_effects(), controller.get_last_political_breakdown(), index):
		_check_eq(_text(ui, "ReportPolicy_%s_text" % row[0]), row[2], "report policy row " + row[0])
	var reasons := PolicyFeedback.pressure_reasons(controller.get_last_politics(), controller.get_last_political_breakdown(), controller.get_last_policy_effects())
	for i in reasons.size():
		_check_eq(_text(ui, "ReportPressure_%d_text" % i), reasons[i], "report pressure reason %d" % i)
	_check(_node(ui, "ReportPressure_%d" % reasons.size()) == null, "no stale pressure rows")
	var text := shown.to_lower()
	for word in ["roll", "rng", "seed", "draw", "stream", "random", "index"]:
		_check(RegEx.create_from_string("\\b" + word + "\\b").search(text) == null, "no random detail in the report: " + word)
	await _close_report(ui)
	return shown


func _play_normal_p9() -> void:
	var dir := _fresh_dir("p9_normal")
	var ui = await _launch(dir)
	for key in ["normal", "governance", "legacy"]:
		_check(_visible(ui, "Choose_" + key), "selector offers " + key)
	_check(_node(ui, "Slot_legacy") == null and _node(ui, "Slot_compound") == null and _visible(ui, "BackToCurrent"), "the archive is not a card; the governance archive offers a way back")
	_check_eq(_text(ui, "Choose_governance"), "Governance", "challenge slot named")
	_check(_node(ui, "Choose_legacy").get("style") == "quiet" and _node(ui, "Choose_legacy").size.x < _node(ui, "Choose_governance").size.x, "Archive is quiet and compact")
	await _tap_node(ui, "Choose_legacy")
	_check_eq(_legacy_calls, 1, "the crisis archive opens through its own scene")
	ui.go_back()
	_check_eq([_current_calls, _quit_calls], [1, 0], "Back on the governance archive returns to the current settlements")
	await _tap_node(ui, "Choose_normal")
	_check_eq(_controller(ui).get_directory(), dir + "/normal", "Normal slot path")
	_check_eq(_text(ui, "HeaderMonth"), "Mar 1250", "header date")
	_check_has(_text(ui, "Objective"), "set taxes, rationing and immigration on Governance", "Normal objective")
	_check_eq(_text(ui, "PolicyCardTitle"), "Policies: Taxation Normal · Rationing Full · Immigration Controlled", "default policies on Overview")
	_check(_node(ui, "PoliticsCard").get_index() < _node(ui, "PolicyCard").get_index() and _node(ui, "PolicyCard").get_index() < _node(ui, "SeasonCard").get_index(),
		"policy card after the political card")
	_check_crisis_card(ui, "Normal March")
	var month := _check_political_card(ui, "Normal March")
	_check_eq([month.unrest_after, month.legitimacy_after, month.risk_bp], [4, 61, 0], "Normal March projection is P8's")
	await _tap_node(ui, "NavGovernance")
	_check_governance(ui, "Normal March")
	_check_eq(_text(ui, "PolicyStatus_taxation"), "In force: Normal. Can change this month.", "taxation available")
	_check_eq(_text(ui, "PolicyEffect_taxation"), "Taxes bring +3 Coin this month (Normal +3). Households need 12 food and 4 heating wood from the store, the usual amount.", "Normal taxes")
	_check_eq(_text(ui, "PolicyMood_taxation"), "Taxes: no grievance; people are used to Normal.", "no tax grievance")
	await _tap_node(ui, "Policy_taxation_high")
	_check_eq(_p9(ui).get_planned_policies().taxation, "high", "a tap plans High taxes")
	_check_governance(ui, "High planned")
	_check_eq(_text(ui, "PolicyStatus_taxation"), "In force: Normal. Planned: High; sealing it holds Taxation until June 1250.", "the lock is named before sealing")
	_check_eq(_text(ui, "PolicyEffect_taxation"), "Taxes bring +5 Coin this month (Normal +3). Households need 14 food and 5 heating wood from the store (110%; at Normal 12 and 4).", "High taxes")
	_check_eq(_text(ui, "PolicyMood_taxation"), "Taxes grievance +10: 1 step heavier than people are used to Normal: +4; shock of the change +6 (fades 2 a month).", "High taxes grievance")
	_check_eq(_text(ui, "PolicyTarget"), "Pressure target 10 = hardship 0 + taxes 10 + food support 0.", "target split")
	_check_eq(_text(ui, "PolicyCompare"), "With the planned policies: Unrest 10 → 10, +5 Coin, 0 food withheld.\nKeeping the policies in force: Unrest 10 → 4, +3 Coin, 0 food withheld.", "planned against in force")
	await _tap_node(ui, "Policy_taxation_normal")
	_check(_p9(ui).policy_changes().is_empty(), "tapping the stance in force reverts the change")
	await _tap_node(ui, "Policy_taxation_high")
	await _tap_node(ui, "Policy_taxation_high")
	_check_eq(_p9(ui).policy_changes().size(), 1, "a repeated tap is idempotent")
	await _tap_node(ui, "NavOverview")
	_check_eq(_text(ui, "PolicyCardTitle"), "Policies: Taxation High · Rationing Full · Immigration Controlled (planned)", "Overview shows the planned policies")
	month = _check_political_card(ui, "Normal March, High taxes")
	_check_eq([month.unrest_after, month.legitimacy_after, month.risk_bp], [10, 61, 0], "High taxes hold Unrest at 10")
	_check_has(_text(ui, "PoliticsReasons"), "Taxes grievance +10", "the grievance is a reason of its own")
	_check_has(_text(ui, "PoliticsReasons"), "Pressure target 10 = hardship 0 + taxes 10 + food support 0.", "the target is split")
	_check_has(_text(ui, "SealHint"), "1 unsealed change", "the policy change counts as a plan change")
	var token := _p9(ui).get_seal_token()
	ui.end_seal_debounce()
	await _frames(1)
	await _tap_node(ui, "SealButton")
	await _tap_node(ui, "SealButton")
	_check_eq(_p9(ui).get_seal_token(), token + 1, "a double tap seals exactly once")
	_check_eq([_p9(ui).get_policies().taxation, _p9(ui).get_political_draws()], ["high", 1], "the Seal committed the stance and drew one roll")
	var report := await _check_political_report(ui)
	_check_has(report, "Unrest 10 → 10", "Normal report politics")
	var policy_report := await _check_policy_report(ui)
	_check_has(policy_report, "Policies: Taxation High (was Normal), Rationing Full, Immigration Controlled.", "the sealed change is reported")
	_check_has(policy_report, "Next changes: Taxation from June 1250, Rationing now, Immigration now.", "the next changes are named")
	await _tap_node(ui, "NavGovernance")
	_check_governance(ui, "Normal April")
	_check_eq(_text(ui, "PolicyStatus_taxation"), "In force: High. Next change from June 1250.", "taxation cools down")
	_check(_disabled(ui, "Policy_taxation_low") and not _disabled(ui, "Policy_taxation_high"), "only the stance in force can be chosen")
	await _tap_node(ui, "Policy_taxation_low")
	_check_eq(_p9(ui).get_planned_policies().taxation, "high", "a disabled stance does nothing")
	await _tap_node(ui, "Policy_rationing_cautious")
	_check_eq(_p9(ui).get_planned_policies().rationing, "cautious", "rationing has its own cooldown")
	_check_governance(ui, "Cautious planned")
	_check_has(_text(ui, "PolicyEffect_rationing"), "withheld by Cautious rationing", "withheld food is named")
	await _tap_node(ui, "RevertPolicies")
	_check(_p9(ui).policy_changes().is_empty(), "Revert policies restores the stances in force")
	await _tap_node(ui, "NavOverview")
	await _check_modal_guards(ui)
	await _tap_node(ui, "Scenarios")
	await _unmount(ui)


func _play_governance_overthrow() -> void:
	var dir := _fresh_dir("p9_overthrow")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_governance")
	_check_eq(_controller(ui).get_directory(), dir + "/governance", "governance slot path")
	_check_eq(_text(ui, "HeaderMonth"), "Jun 1252", "opens in June 1252")
	_check_has(_text(ui, "Objective"), "0/3, Coin 15", "no safe month counted, treasury shown")
	_check_has(_text(ui, "Objective"), "at least 24 Coin", "the treasury goal is explained")
	_check(_disabled(ui, "LastMonth"), "opening has no invented report")
	_check_eq(_text(ui, "PolicyCardTitle"), "Policies: Taxation Very high · Rationing Strict · Immigration Closed", "the old lord's policies")
	_check_eq(_text(ui, "PolicyCardLine"), "This plan: Taxes +7 Coin · 8 food withheld · up to 0 newcomers · policy grievance +40 toward Unrest. Change them on Governance.", "compact Overview policy line")
	var month := _check_political_card(ui, "governance unchanged")
	_check_eq([month.unrest_after, month.legitimacy_after, month.risk_bp], [95, 30, 775], "unchanged plan projection")
	for reason in ["Food short by 9 of 15 (8 withheld by Strict rationing).",
			"Taxes grievance +20: 2 steps heavier than people are used to Normal: +8; shock of the change +12 (fades 2 a month).",
			"Food support grievance +20: 2 steps heavier than people are used to Full: +8; shock of the change +12 (fades 2 a month).",
			"Pressure target 100 = hardship 60 + taxes 20 + food support 20.", "The target pulls Unrest up, by at most 10 a month."]:
		_check_has(_text(ui, "PoliticsReasons"), reason, "unchanged reason: " + reason)
	await _tap_node(ui, "NavGovernance")
	_check_governance(ui, "governance unchanged")
	_check_eq(_text(ui, "PolicyEffect_rationing"), "The store gives up to 7 of the 15 food households need (50%). Short 9: 8 withheld by Strict rationing, 1 more missing from the store. Every unmet unit counts as hardship.", "rationing shortfalls apart")
	_check_eq(_text(ui, "PolicyEffect_taxation"), "Taxes bring +7 Coin this month (Normal +3). Households need 15 food and 0 heating wood from the store (120%; at Normal 12 and 0).", "very high taxes")
	_check_eq(_text(ui, "PolicyEffect_immigration"), "Up to 0 newcomers a month (Closed), only into spare homes after a fully met month; 8 spare places. Nobody arrives after this month.", "closed immigration")
	await _tap_node(ui, "NavOverview")
	var record: Dictionary = _p9(ui).get_forecast().get_record()
	_check(await _seal_via_ui(ui), "the unchanged plan can be sealed")
	_check_eq(_p9(ui).get_last_outcome().record, record, "sealed exactly the forecast month")
	_check(not _p9(ui).is_terminal(), "June survives its 7.75 % risk")
	await _check_policy_report(ui)
	_check(await _seal_via_ui(ui), "July can be sealed")
	_ended_p7(ui, "overthrown")
	_check(not _visible(ui, "NavGovernance"), "no Governance after the end")
	_check_has(_text(ui, "Objective"), "July 1252", "names the sealed month")
	var shown := await _check_political_report(ui)
	_check_has(shown, "Unrest 95 → 100", "overthrow report politics")
	_check_has(await _check_policy_report(ui), "Pressure target 100 = hardship 77 + taxes 17 + food support 17 (capped at 100).", "the capped target is explained")
	await _check_modal_guards(ui)
	await _unmount(ui)
	ui = await _launch(dir)
	await _tap_node(ui, "Choose_governance")
	_ended_p7(ui, "overthrown")
	_check_eq(_p9(ui).get_political_draws(), 2, "reopening draws nothing")
	_check_eq(await _open_report(ui), shown, "terminal report survives reopen")
	await _close_report(ui)
	await _tap_and_answer(ui, "RestartScenario", true)
	_check_eq(_text(ui, "HeaderMonth"), "Jun 1252", "restart returns to June 1252")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 85  ·  Legitimacy 30", "restart restores the opening values")
	_check_eq(_text(ui, "PolicyCardTitle"), "Policies: Taxation Very high · Rationing Strict · Immigration Closed", "restart restores the old policies")
	_check(_disabled(ui, "LastMonth") and _node(ui, "ReportBody").get_child_count() == 0, "restart clears the attempt view")
	await _unmount(ui)


func _play_governance_recovery() -> void:
	var dir := _fresh_dir("p9_recovery")
	var ui = await _launch(dir)
	await _tap_node(ui, "Choose_governance")
	await _tap_node(ui, "NavGovernance")
	await _tap_node(ui, "Policy_taxation_normal")
	await _tap_node(ui, "Policy_rationing_full")
	_check_eq(_text(ui, "PolicyChanges"), "2 policy changes planned; committed only when you seal.", "two planned changes")
	_check_governance(ui, "prepared policies")
	_check_eq(_text(ui, "PolicyMood_taxation"), "Taxes: no grievance; people are used to Normal.", "restored taxes carry no shock")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "food", "5")
	_check_eq(_controller(ui).get_workforce_plan().jobs, {"food": 5, "stone": 4, "wood": 0}, "reassigned by touch")
	await _tap_node(ui, "NavOverview")
	_check_eq(_text(ui, "PolicyCardLine"), "This plan: Taxes +3 Coin · up to 0 newcomers · no policy grievance. Change them on Governance.", "prepared policy line")
	var first := _check_political_card(ui, "prepared June")
	_check_eq([first.unrest_after, first.risk_bp], [79, 0], "prepared plan brings Unrest below 80")
	var expected := [[79, 31, 1, "18"], [73, 32, 2, "21"], [67, 33, 3, "24"]]
	for i in 3:
		await _seal_exact(ui)
		var values := _p9(ui).get_political()
		_check_eq([values.unrest, values.legitimacy, _p9(ui).get_objective().met, _text(ui, "HeaderRes_coin")], expected[i], "after Seal %d" % (i + 1))
		await _check_political_report(ui)
		await _check_policy_report(ui)
		if i == 0:
			await _tap_node(ui, "NavGovernance")
			_check_governance(ui, "July")
			_check_eq([_text(ui, "PolicyStatus_taxation"), _text(ui, "PolicyStatus_immigration")],
				["In force: Normal. Next change from September 1252.", "In force: Closed. Can change this month."], "each family's own cooldown")
			await _tap_node(ui, "NavOverview")
			await _unmount(ui)
			ui = await _launch(dir)
			await _tap_node(ui, "Choose_governance")
			_check(not _disabled(ui, "LastMonth") and not _visible(ui, "ReportOverlay"), "report available, not forced, after a cold start")
			_check_eq(_p9(ui).get_policies(), {"immigration": "closed", "rationing": "full", "taxation": "normal"}, "sealed policies persist")
		if i < 2:
			_check_has(_text(ui, "Objective"), "%d/3" % expected[i][2], "objective count after Seal %d" % (i + 1))
	_ended_p7(ui, "complete")
	_check_has(_text(ui, "Objective"), "the treasury reached 24 Coin", "completion explains the condition")
	_check_eq(_text(ui, "HeaderMonth"), "Sep 1252", "completed at the opening of September")
	_check_eq(_p9(ui).get_political_draws(), 3, "one roll per Seal")
	await _tap_node(ui, "Scenarios")
	await _tap_node(ui, "Choose_normal")
	_check_eq([_p9(ui).get_political(), _p9(ui).get_policies()], [{"legitimacy": 60, "unrest": 10}, Policy.DEFAULTS], "Normal untouched by the challenge")
	await _unmount(ui)


func _faults_p9() -> void:
	var io := FaultIOScript.new()
	var ui = await _launch(_fresh_dir("p9_fault"), BASE, 1, Vector4.ZERO, io)
	await _tap_node(ui, "Choose_governance")
	await _tap_node(ui, "NavGovernance")
	await _tap_node(ui, "Policy_taxation_normal")
	await _tap_node(ui, "Policy_rationing_full")
	await _tap_node(ui, "NavPeople")
	await _type_value(ui, "food", "5")
	await _tap_node(ui, "NavOverview")
	io.fail_write = true
	await _seal_via_ui(ui)
	_check_has(_text(ui, "BannerTitle"), "June 1252 could not be saved", "failure names the month")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 85  ·  Legitimacy 30", "failed seal shows no unsaved politics")
	_check_eq([_p9(ui).get_policies(), _p9(ui).get_political_draws()], [PolicySlot.GOVERNANCE_POLICY, 0], "failed seal commits no policy and no draw")
	_check(_disabled(ui, "Scenarios"), "recovery controls own the pending result")
	await _tap_node(ui, "NavGovernance")
	_check(_disabled(ui, "Policy_taxation_low") and _disabled(ui, "RevertPolicies"), "no policy edit while the result is pending")
	await _tap_node(ui, "NavOverview")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check_eq(_text(ui, "PoliticsValues"), "Unrest 79  ·  Legitimacy 31", "retry commits the pending month once")
	_check_eq([_p9(ui).get_last_politics().roll, _p9(ui).get_political_draws(), _p9(ui).get_policy_eligibility().taxation], [1783, 1, JUNE_1252 + 3],
		"the same roll and one policy change, not a reroll")
	_check_eq(_text(ui, "PolicyCardTitle"), "Policies: Taxation Normal · Rationing Full · Immigration Closed", "the retried policies are in force")
	await _unmount(ui)


func _debug_p9() -> void:
	var ui = await _launch(_fresh_dir("p9_debug"))
	await _tap_node(ui, "Choose_governance")
	await _tap_node(ui, "NavDebug")
	for run in ["PolicyReplayRun", "CrisisReplayRun", "PoliticalReplayRun", "SeasonReplayRun", "ReplayRun"]:
		_check(_visible(ui, run), "replay on Debug: " + run)
	var status := _text(ui, "SaveStatus")
	_check_has(status, "policies in force: " + JSON.stringify(PolicySlot.GOVERNANCE_POLICY, "", true), "policies on Debug")
	_check_has(status, "eligible from (month index): ", "eligibility on Debug")
	_check_has(status, "policy memory: ", "memory on Debug")
	_check_has(status, "\"ration_pct\":50", "policy modifiers on Debug")
	await _tap_node(ui, "PolicyReplayRun")
	for i in 1500:
		if not ui.get_policy_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	var policy_status := _text(ui, "PolicyReplayStatus")
	_check(policy_status.contains("MATCH (94650074)") and not policy_status.contains("SELF-MATCH"), "policy replay status: " + policy_status)
	_check(ui.get_policy_replay_result().get("ok", false), "policy replay ok")
	_check_eq(_finals(_controller(ui).get_directory()), 1, "replays never write a save")
	_check_eq([_p9(ui).get_political_draws(), _p9(ui).get_event_draws()], [0, 0], "replays never touch the slot streams")
	await _tap_node(ui, "CrisisReplayRun")
	for i in 900:
		if not ui.get_crisis_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	_check_has(_text(ui, "CrisisReplayStatus"), "MATCH (dab0a490)", "P8 crisis pin still validated")
	await _tap_node(ui, "PoliticalReplayRun")
	for i in 600:
		if not ui.get_political_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	_check_has(_text(ui, "PoliticalReplayStatus"), "MATCH (6dc7f959)", "P7 political pin still validated")
	for i in 600:
		if not ui.get_replay_result().is_empty():
			break
		await _frames(1)
	if OS.is_debug_build():
		_check_has(_text(ui, "ReplayStatus"), "MATCH (bba281d0)", "P4 reference pin still validated")
	await _tap_node(ui, "SeasonReplayRun")
	for i in 600:
		if not ui.get_season_replay_result().is_empty():
			break
		await _frames(1)
	await _frames(2)
	_check_has(_text(ui, "SeasonReplayStatus"), "MATCH (8c603b11)", "P6 seasonal pin still validated")
	await _tap_node(ui, "NavOverview")
	_check(not _visible(ui, "PolicyReplayRun"), "no replay controls on Overview")
	await _unmount(ui)


## Real SceneTree round trips through actual scene changes: P9 -> Archive (P8)
## -> Back (button and Android Back) -> P9, and P9 -> P8 -> P7 -> P6 -> P5 and
## back the same way. No slot is opened, so no save is read or written.
func _archive_roundtrips_p9() -> void:
	for how in ["button", "android"]:
		change_scene_to_file(P9_SCENE)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P9_SCENE, "P9 is the current scene (%s)" % how)
		if current_scene == null:
			return
		_check(_visible(current_scene, "Choose_governance") and _visible(current_scene, "Choose_legacy"), "P9 selector offers the Archive")
		await _tap_current("Choose_legacy")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P8_SCENE, "Archive really changes to the P8 scene (%s)" % how)
		if current_scene == null or current_scene.scene_file_path != P8_SCENE:
			break
		_check_eq(_text(current_scene, "ArchiveHeading"), "Crisis archive", "crisis archive is named")
		for key in ["normal", "compound"]:
			_check(_visible(current_scene, "Choose_" + key), "P8 slot still offered: " + key)
		_check(current_scene.get_controller() == null, "no archived slot is opened by navigating")
		if how == "button":
			await _tap_current("BackToCurrent")
		else:
			current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == P9_SCENE, "Back really returns to P9 (%s)" % how)
	change_scene_to_file(P9_SCENE)
	await _frames(4)
	for target in [P8_SCENE, P7_SCENE, P6_SCENE, P5_SCENE]:
		await _tap_current("Choose_legacy")
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == target, "Archive reaches " + target)
		if current_scene == null or current_scene.scene_file_path != target:
			break
	var back := [["BackToCurrent", P6_SCENE], ["android", P7_SCENE], ["BackToCurrent", P8_SCENE], ["android", P9_SCENE]]
	for step in back:
		if current_scene == null:
			break
		if step[0] == "android":
			current_scene.notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
		else:
			await _tap_current(step[0])
		await _frames(4)
		_check(current_scene != null and current_scene.scene_file_path == step[1], "Back returns to " + step[1])
		if current_scene == null or current_scene.scene_file_path != step[1]:
			break
	if current_scene != null:
		current_scene.queue_free()
		await _frames(2)


func _layout_p9(view: Vector2, scale: float, insets: Vector4) -> void:
	var ui = await _launch(_fresh_dir("p9_layout"), view, scale, insets)
	var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale).grow(1)
	for button in ["Choose_normal", "Choose_governance", "Choose_legacy"]:
		_check(safe.encloses(_node(ui, button).get_global_rect()), "selector fits %s at %s" % [button, view])
	await _tap_node(ui, "Choose_governance")
	await _seal_exact(ui)
	for nav in ["NavGovernance", "NavProjects", "NavPeople", "NavEconomy", "NavDebug", "NavOverview"]:
		await _tap_node(ui, nav)
		_check_eq(_visible(ui, "SealButton"), nav == "NavOverview", "only Overview has seal")
		_check_eq(_visible(ui, "GovernancePage"), nav == "NavGovernance", "Governance page only on its tab")
		_check_eq(_visible(ui, "PolicyCard"), nav == "NavOverview", "policy card only on Overview")
		for fixed in ["TopBar", "Scroll", "NavRail", "NavGovernance", "Scenarios", "NavDebug", "SealBar"]:
			if _visible(ui, fixed):
				_check(safe.encloses(_node(ui, fixed).get_global_rect()), "%s %s safe at %s" % [nav, fixed, view])
		_check(_node(ui, "Pages").get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "no horizontal clipping " + nav)
	for nav in ["NavOverview", "NavPeople", "NavProjects", "NavEconomy", "NavGovernance", "Scenarios", "NavDebug"]:
		var rect := (_node(ui, nav) as Control).get_global_rect()
		_check(rect.size.y >= 44.0 * scale - 1.0, "%s is a full touch target at %s" % [nav, view])
	await _tap_node(ui, "NavGovernance")
	for family in Policy.FAMILIES:
		for stance in Policy.STANCES[family]:
			var button := _node(ui, "Policy_%s_%s" % [family, stance]) as Control
			_scroll(ui).ensure_control_visible(button)
			await _frames(2)
			var rect := button.get_global_rect()
			_check(rect.size.y >= 44.0 * scale - 1.0 and rect.size.x >= 44.0 * scale - 1.0, "%s %s is a full touch target at %s" % [family, stance, view])
			_check(_scroll(ui).get_global_rect().grow(1.0).encloses(rect) and safe.encloses(rect), "%s %s reachable at %s" % [family, stance, view])
	await _tap_node(ui, "Policy_taxation_normal")
	_check_eq(_p9(ui).get_planned_policies().taxation, "normal", "a stance tap works at %s" % view)
	await _tap_node(ui, "NavOverview")
	var card := _node(ui, "PolicyCard") as Control
	_check(card.get_combined_minimum_size().x <= _scroll(ui).size.x + 1, "policy card fits at %s" % view)
	_check(card.size.y < _scroll(ui).size.y, "policy card is compact at %s" % view)
	_check(safe.encloses(_node(ui, "LastMonth").get_global_rect()), "Last month button safe at %s" % view)
	await _check_modal_scroll(ui, view, scale, insets, view.y < 700.0)
	await _unmount(ui)
