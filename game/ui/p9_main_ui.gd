extends "res://ui/p8_main_ui.gd"
## P9 governing policies on the P8 crisis pages: the same selector, restart,
## Last month popup, political and crisis cards and landscape layout, over P9
## slots, plus a Governance tab in the rail (between Economy and Scenarios).
##
## Governance: one compact card per policy family with its stances as
## touch buttons (the planned stance selected; stances that cannot be chosen
## while the family cools down are disabled), the stance in force, the exact
## next month it can change, the exact effects of the planned stance in this
## month's forecast (Coin from taxes, household top-up need, the food cap with
## the withheld, store and override shortfalls apart, the immigration limit)
## and, for taxes and food support, what people are used to, the shock of a
## change and the grievance. A summary card compares the planned policies
## with the policies in force and splits the pressure target into hardship
## and grievance. Changes are free, recorded in the plan (Undo, Reset All,
## Revert policies) and committed only by Seal.
##
## Overview adds a compact policy card; the political card explains the
## target with the grievance apart; the Last month popup adds a Policies card
## after Politics. The P8 crisis settlements open unchanged in their own scene
## through the quiet Archive button; that scene's Back returns here. Since P10
## this selector is itself archived: Back to current settlements and Android
## Back on it change scene to the P10 selector.
const PolicyController := preload("res://app/p9_month_controller.gd")
const PolicySlot := preload("res://domain/p9_state.gd")
const Policy := preload("res://domain/p9_policy.gd")
const PolicyFeedback := preload("res://ui/p9_feedback.gd")
const PolicyReplay := preload("res://app/p9_replay_diagnostic.gd")
const CRISIS_ARCHIVE_SCENE := "res://ui/p8_main.tscn"
const POLICY_CURRENT_SCENE := "res://ui/p10_main.tscn"
const GOVERNANCE_TAB := 5
const POLICY_DESCRIPTIONS := {
	"normal": "Endless, from March 1250. Set taxes, rationing and immigration on Governance; people get used to a policy slowly and resent sudden burdens.",
	"governance": "June 1252. The old lord left very high taxes and strict rations: ease the burden, feed the town and rebuild the treasury.",
}

var _governance_page: Control
var _governance_intro: Label
var _policy_compare: Label
var _policy_target: Label
var _policy_changes: Label
var _policy_notice: Label
var _policy_revert
var _policy_ui: Dictionary = {}
var _policy_card: PanelContainer
var _policy_card_title: Label
var _policy_card_line: Label
var _policy_notice_text := ""
var _policy_replay_label: Label
var _policy_replay_text := "Policy replay: not run"
var _policy_replay_result: Dictionary = {}


func _init() -> void:
	save_root = PolicyController.P9_ROOT


func _ready() -> void:
	if OS.get_cmdline_user_args().has(COMMAND_ARG):
		# In-memory only: no controller, no storage access, no save side effect.
		var result := ReplayDiagnosticScript.run()
		print("towngame P4 replay diagnostic: ", JSON.stringify(diagnostic_summary(result)))
		var seasonal := SeasonReplay.run()
		print("towngame P6 seasonal replay diagnostic: ", JSON.stringify(SeasonReplay.summary(seasonal)))
		var political := PoliticalReplay.run()
		print("towngame P7 political replay diagnostic: ", JSON.stringify(PoliticalReplay.summary(political)))
		var crises := CrisisReplay.run()
		print("towngame P8 crisis replay diagnostic: ", JSON.stringify(CrisisReplay.summary(crises)))
		var policies := PolicyReplay.run()
		print("towngame P9 policy replay diagnostic: ", JSON.stringify(PolicyReplay.summary(policies)))
		get_tree().quit(0 if result.ok and seasonal.ok and political.ok and crises.ok and policies.ok else 1)
		return
	super._ready()


func _build_selector() -> Control:
	var list := _vbox(14, "ScenarioSelector")
	list.alignment = BoxContainer.ALIGNMENT_CENTER
	var heading := _hbox(12)
	heading.add_child(_icon("home", ThemeScript.ACCENT, 34))
	heading.add_child(_label("TownGame", "NumberLabel"))
	heading.add_child(_label("Governance archive", "SectionLabel", "ArchiveHeading"))
	heading.add_child(_spacer())
	# Compact and quiet: the crisis settlements are an archive, not a third choice.
	heading.add_child(_button("Archive", "Choose_legacy", _open_legacy, "quiet", "next"))
	heading.add_child(_button("Back to current settlements", "BackToCurrent", _open_current, "normal", "home"))
	list.add_child(heading)
	list.add_child(_label("Each settlement saves separately and is never changed by going back. Choose one to start or continue from its last save.", "MutedLabel", "", true))
	for key in PolicySlot.POLICY_SETTLEMENTS:
		var normal: bool = key == "normal"
		list.add_child(_slot_card(key, PolicySlot.POLICY_SETTLEMENTS[key], "SANDBOX" if normal else "CHALLENGE", POLICY_DESCRIPTIONS[key],
			_choose.bind(key), "primary" if normal else "normal", "home" if normal else "policy"))
	return list


func _build() -> void:
	super._build()
	_governance_page = _build_governance()
	_scroll.get_child(0).add_child(_governance_page)
	_pages.append(_governance_page)
	_make_passive(_governance_page)


## Governance sits after Economy, before Scenarios and the quiet Debug.
func _build_nav() -> Control:
	var rail := super._build_nav()
	var button = _button("Governance", "NavGovernance", show_tab.bind(GOVERNANCE_TAB), "nav", "policy")
	button.left_aligned = true
	button.font_size = ThemeScript.FS_BODY
	rail.add_child(button)
	rail.move_child(button, 4)
	_nav_buttons.append(button)
	return rail


func _build_governance() -> Control:
	var page := _vbox(10, "GovernancePage")
	page.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var summary := _card("Governance", "GovernanceSummary", "policy")
	var body := _body(summary)
	_governance_intro = _label("Policies are free. A change applies to the month you seal it in and then holds for at least %d months. Heavier taxes and less food support anger people beyond any real shortage; they get used to a stance over about a year." % Policy.COOLDOWN_MONTHS,
		"MutedLabel", "GovernanceIntro", true)
	body.add_child(_governance_intro)
	_policy_target = _label("", "", "PolicyTarget", true)
	body.add_child(_policy_target)
	_policy_compare = _label("", "", "PolicyCompare", true)
	body.add_child(_policy_compare)
	var row := _hbox(10)
	_policy_changes = _label("", "MutedLabel", "PolicyChanges", true)
	_policy_changes.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_policy_changes)
	_policy_revert = _button("Revert policies", "RevertPolicies", _on_revert_policies, "quiet")
	row.add_child(_policy_revert)
	body.add_child(row)
	_policy_notice = _label("", "WarnLabel", "PolicyNotice", true)
	_policy_notice.visible = false
	body.add_child(_policy_notice)
	page.add_child(summary)
	for family in Policy.FAMILIES:
		var card := _card(Policy.FAMILY_LABELS[family], "PolicyFamily_" + family, PolicyFeedback.ICONS[family])
		var box := _body(card)
		var status := _label("", "ValueLabel", "PolicyStatus_" + family, true)
		box.add_child(status)
		var options := _flow("PolicyOptions_" + family)
		var buttons := {}
		for stance in Policy.STANCES[family]:
			var option = _button(Policy.STANCE_LABELS[stance], "Policy_%s_%s" % [family, stance], _on_policy_pressed.bind(family, stance), "normal")
			option.custom_minimum_size.x = _px(160)
			options.add_child(option)
			buttons[stance] = option
		box.add_child(options)
		var effect := _label("", "", "PolicyEffect_" + family, true)
		box.add_child(effect)
		var mood := _label("", "MutedLabel", "PolicyMood_" + family, true)
		mood.visible = Policy.GRADED.has(family)
		box.add_child(mood)
		page.add_child(card)
		_policy_ui[family] = {"status": status, "buttons": buttons, "effect": effect, "mood": mood}
	return page


func _build_overview() -> Control:
	var page := super._build_overview()
	_policy_card = _card("", "PolicyCard")
	var body := _body(_policy_card)
	var head := _hbox(10)
	head.add_child(_icon("policy", ThemeScript.ACCENT, 26))
	_policy_card_title = _label("", "SectionLabel", "PolicyCardTitle", true)
	head.add_child(_policy_card_title)
	body.add_child(head)
	_policy_card_line = _label("", "MutedLabel", "PolicyCardLine", true)
	body.add_child(_policy_card_line)
	page.add_child(_policy_card)
	# After the scenario, crisis and political cards.
	page.move_child(_policy_card, page.get_node("PoliticsCard").get_index() + 1)
	return page


func _build_debug() -> Control:
	var page := super._build_debug()
	var card := _card("Policy replay", "PolicyReplayCard")
	var body := _body(card)
	var row := _hbox(10)
	row.add_child(_button("Run policy replay", "PolicyReplayRun", _on_policy_replay_pressed, "normal"))
	_policy_replay_label = _label(_policy_replay_text, "DebugLabel", "PolicyReplayStatus", true)
	_policy_replay_label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(_policy_replay_label)
	body.add_child(row)
	body.add_child(_label("In-memory P9 replay of the three Governance routes and up to %d Normal months, run twice; it never opens a save." % PolicyReplay.NORMAL_MONTHS, "DebugLabel", "PolicyReplayNote", true))
	page.add_child(card)
	page.move_child(card, 4)
	return page


func _choose(key: String) -> void:
	if not _selector.visible:
		return
	_scenario = PolicyController.new(key, save_root, storage_io)
	_controller = _scenario
	_scenario.open()
	_selector.hide()
	_settlement.show()
	_show_raw = false
	_seal_locked = false
	_policy_notice_text = ""
	show_overview()


## The archive is the P8 crisis selector scene (which keeps its own P7 archive).
func _open_legacy() -> void:
	if not _selector.visible:
		return
	if legacy_handler.is_valid():
		legacy_handler.call()
	else:
		get_tree().change_scene_to_file(CRISIS_ARCHIVE_SCENE)


## Navigation only: opens, writes, migrates or deletes no save.
func _open_current() -> void:
	if not _selector.visible:
		return
	if current_handler.is_valid():
		current_handler.call()
	else:
		get_tree().change_scene_to_file(POLICY_CURRENT_SCENE)


## Since P10 this selector is an archive: Back on it returns to the current settlements.
func go_back() -> void:
	if _selector != null and _selector.visible and not _report_open():
		_open_current()
		return
	super.go_back()


func get_policy_replay_result() -> Dictionary:
	return _policy_replay_result


func _policy() -> PolicyController:
	return _scenario as PolicyController


func _name_of_slot() -> String:
	return PolicySlot.POLICY_SETTLEMENTS[_scenario.get_scenario()]


func show_tab(tab: int) -> void:
	if tab != GOVERNANCE_TAB:
		_policy_notice_text = ""
		super.show_tab(tab)
		return
	if _scenario == null or _report_open() or _scenario.is_terminal() or _overlay == null or _overlay.visible:
		return
	_end_edit(true)
	_tab = tab
	_notice = ""
	_alloc_notice.clear()
	_policy_notice_text = ""
	var touch_scroll := _scroll as ScrollScript
	touch_scroll.stop_inertia("navigation")  # no fling carries over to the next tab
	_refresh()
	touch_scroll.scroll_vertical = 0
	set_process(false)


func layout_report() -> Dictionary:
	if _tab != GOVERNANCE_TAB:
		return super.layout_report()
	return {
		"size": size / _ui_scale, "scale": _ui_scale, "compact": _compact, "tiny": _tiny, "narrow": _narrow,
		"insets": _insets, "tab": "Governance",
	}


## Seven rail entries (six tabs and Scenarios): a slightly shorter rail keeps
## every entry, still at least 46 logical px tall, inside the safe area at a
## 590 logical px landscape height with insets.
func _apply_layout() -> void:
	super._apply_layout()
	if _nav_rail == null or _switch == null:
		return
	var height := 46.0 if _tiny else (48.0 if _compact else 52.0)
	_nav_rail.add_theme_constant_override("separation", int(_px(3.0 if _tiny else (4.0 if _compact else 5.0))))
	for button in _nav_buttons:
		button.custom_minimum_size = Vector2(_px(height), _px(height))
	_switch.custom_minimum_size = Vector2(_px(height), _px(height))


func _refresh() -> void:
	if _scenario == null:
		return
	super._refresh()
	_nav_buttons[GOVERNANCE_TAB].visible = not _scenario.is_terminal()
	_render_governance()


func _on_policy_pressed(family: String, stance: String) -> void:
	if not _can_edit() or _report_open():
		return
	var ok := _policy().set_policy(family, stance)
	_policy_notice_text = "" if ok else "\n".join(PackedStringArray(_policy().get_errors()))
	_refresh()


func _on_revert_policies() -> void:
	if not _can_edit() or _report_open():
		return
	_policy().revert_policies()
	_policy_notice_text = ""
	_refresh()


func _render_governance() -> void:
	var views := _policy().get_policy_views()
	if views.is_empty():
		return
	var editable := _can_edit()
	var effects := _policy().get_policy_effects()
	var forecast := _policy().get_policy_forecast()
	for view in views:
		var family: String = view.family
		var ui: Dictionary = _policy_ui[family]
		_set_text(ui.status, PolicyFeedback.status_line(view))
		for option in view.options:
			var button = ui.buttons[option.id]
			button.selected = option.id == view.planned
			button.disabled = not editable or not option.allowed
		_set_text(ui.effect, PolicyFeedback.effect_line(family, effects))
		ui.effect.visible = not effects.is_empty()
		if Policy.GRADED.has(family):
			var mood := PolicyFeedback.grievance_line(family, forecast[family]) if not forecast.is_empty() else ""
			_set_text(ui.mood, mood)
			ui.mood.visible = not mood.is_empty()
	var breakdown := _policy().get_political_breakdown()
	_set_text(_policy_target, PolicyFeedback.target_line(breakdown) if not breakdown.is_empty() else "")
	_policy_target.visible = not breakdown.is_empty()
	var changes := _policy().policy_changes()
	var compare := ""
	if not changes.is_empty():
		var kept := _policy().get_committed_comparison()
		if not kept.is_empty():
			compare = PolicyFeedback.compare_line(_policy().get_political_forecast(), effects, kept.politics, kept.effects)
	_set_text(_policy_compare, compare)
	_policy_compare.visible = not compare.is_empty()
	_set_text(_policy_changes, "No policy change planned." if changes.is_empty() else "%d policy change%s planned; committed only when you seal." % [
		changes.size(), "" if changes.size() == 1 else "s"])
	_policy_revert.disabled = not editable or changes.is_empty()
	_set_text(_policy_notice, _policy_notice_text)
	_policy_notice.visible = not _policy_notice_text.is_empty()


func _render_overview(ov: Dictionary, baseline: StateScript, planning: bool, projects: Array[Dictionary], ap: Dictionary, pending: Dictionary) -> void:
	super._render_overview(ov, baseline, planning, projects, ap, pending)
	_render_policy_card()
	_render_policy_objective(baseline)
	var view := _scenario.get_climate()
	if _forecast_heading.visible and not view.is_empty():
		_forecast_heading.text = "Upcoming forecast  ·  %s (exact for this month's weather, crises and policies)" % Climate.date_label(view)


func _render_policy_card() -> void:
	var planned := _policy().get_planned_policies()
	var committed := _policy().get_policies()
	_policy_card.visible = not committed.is_empty()
	if committed.is_empty():
		return
	var ended := _scenario.is_terminal()
	var shown := committed if ended or planned.is_empty() else planned
	var title := "Policies: " + PolicyFeedback.policies_line(shown)
	if not ended and _policy().policy_changes().size() > 0:
		title += " (planned)"
	_set_text(_policy_card_title, title)
	var line := "" if ended else PolicyFeedback.overview_line(_policy().get_policy_effects(), _policy().get_policy_forecast())
	if not line.is_empty():
		line += " Change them on Governance."
	_set_text(_policy_card_line, line)
	_policy_card_line.visible = not line.is_empty()


func _render_policy_objective(baseline: StateScript) -> void:
	var view := _scenario.get_climate()
	if baseline == null or view.is_empty():
		return
	var objective := _scenario.get_objective()
	match objective.status:
		"overthrown":
			return  # The P7 ending text stands.
		"complete":
			_objective.text = "Unrest stayed below %d with food, heating and homes fully met for %d sealed months in a row, and the treasury reached %d Coin. It is now %s." % [
				Politics.SAFE_BELOW, PoliticalSlot.SAFE_MONTHS, PolicySlot.TREASURY_GOAL, Climate.date_label(view)]
		_:
			if _scenario.get_scenario() == "governance":
				_objective.text = "Ease the old lord's burdens without losing the town: seal %d months in a row with Unrest below %d, food, heating and homes fully met and no crisis, and close with at least %d Coin: %d/%d, Coin %d.\nWithheld rations count as a shortage; at %d or more every Seal carries a chance of overthrow." % [
					PoliticalSlot.SAFE_MONTHS, Politics.SAFE_BELOW, PolicySlot.TREASURY_GOAL, objective.met, PoliticalSlot.SAFE_MONTHS,
					baseline.stocks["coin"], Politics.SAFE_BELOW]
			else:
				_objective.text = "Endless settlement. World pressure grows every month; set taxes, rationing and immigration on Governance. Shortages and resented policies raise Unrest; at %d or more every Seal carries a chance of overthrow." % Politics.SAFE_BELOW


## The political card explains the target with the policy grievance apart.
func _render_politics() -> void:
	super._render_politics()
	var month := _political().get_political_forecast()
	if month.is_empty():
		return
	var reasons := PolicyFeedback.pressure_reasons(month, _policy().get_political_breakdown(), _policy().get_policy_effects())
	reasons.append_array(PoliticalFeedback.legitimacy_reasons(month))
	_set_text(_politics_reasons, "\n".join(reasons))


## The political outcome heads the popup, then the sealed policies, then the
## crises. The P7 pressure rows are replaced by the policy-aware reasons.
func _fill_report(model: Dictionary) -> void:
	super._fill_report(model)
	var record := _policy().get_last_policy()
	if record.is_empty():
		return
	var month := _policy().get_last_politics()
	var breakdown := _policy().get_last_political_breakdown()
	var effects := _policy().get_last_policy_effects()
	var politics := _report_body.get_node_or_null("ReportPolitics") as Control
	if politics != null and not month.is_empty():
		var body := _body(politics)
		var at := -1
		for row in body.get_children():
			if String(row.name).begins_with("ReportPressure_"):
				if at < 0:
					at = row.get_index()
				body.remove_child(row)
				row.queue_free()
		var i := 0
		for reason in PolicyFeedback.pressure_reasons(month, breakdown, effects):
			var label := _report_row(body, "ReportPressure_%d" % i, "check" if month.fully_supplied else "warn",
				ThemeScript.GAIN if month.fully_supplied else ThemeScript.WARN, reason)
			if at >= 0:
				body.move_child(label.get_parent(), at + i)
			i += 1
	var card := _report_card("Policies", "ReportPolicies", "policy")
	_report_body.move_child(card, 1)
	var view := _scenario.get_climate()
	var index: int = view.index if not view.is_empty() else record.index + 1
	for row in PolicyFeedback.report_rows(record, effects, breakdown, index):
		_report_row(_body(card), "ReportPolicy_%s" % row[0], row[1], ThemeScript.WARN if row[1] == "warn" else ThemeScript.ACCENT, row[2])


func _render_debug(baseline: StateScript) -> void:
	super._render_debug(baseline)
	_set_text(_policy_replay_label, _policy_replay_text)
	var lines := PackedStringArray([_save_label.text])
	lines.append("policies in force: " + JSON.stringify(_policy().get_policies(), "", true))
	lines.append("planned policies: " + JSON.stringify(_policy().get_planned_policies(), "", true))
	lines.append("eligible from (month index): " + JSON.stringify(_policy().get_policy_eligibility(), "", true))
	lines.append("policy memory: " + JSON.stringify(_policy().get_policy_memory(), "", true))
	lines.append("policy modifiers: " + JSON.stringify(_policy().get_policy_modifiers(), "", true))
	_set_text(_save_label, "\n".join(lines))


func _on_policy_replay_pressed() -> void:
	_policy_replay_text = "Policy replay: running"
	_refresh()
	await get_tree().process_frame
	_policy_replay_result = PolicyReplay.run()
	_policy_replay_text = PolicyReplay.format_status(_policy_replay_result)
	_refresh()
