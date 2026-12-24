extends "res://tests/p4_ui_test_base.gd"
## Touch, scroll and layout tests of the P4 game UI (ui/p4_main.tscn).
##
##   godot --headless --path . --script res://tests/test_p4_ui_touch.gd
##
## Real engine ScreenTouch / ScreenDrag events PAIRED with the emulated mouse events
## Android adds, pushed into a SubViewport (see p4_ui_test_base.gd; not hardware
## Android verification). Sizes: 1280x590, POCO 2772x1280 at ui scale 2.166 (logical
## 1280x591), desktop 1600x900, 960x540, short heights (1280x380, POCO-wide 2772x760,
## 1280x330) where the pages really scroll, 880x420 narrow, safe-area insets, and a
## long project list. The accepted touch scroll container and the P3 tap button /
## allocation bar are reused unchanged (p3_scroll_container.gd, p3_tap_button.gd,
## p3_alloc_bar.gd); the same patterns as tests/test_p3_ui_touch.gd.
## Exit code 0 when every check passes, 1 otherwise.

const SHORT := Vector2(1280, 380)
const SHORT_POCO := Vector2(2772, 760)
const SHORTEST := Vector2(1280, 330)
const NARROW := Vector2(880, 420)
const SMALL_16_9 := Vector2(960, 540)
const NAVS := ["NavOverview", "NavPeople", "NavProjects", "NavEconomy", "NavDebug"]
const LONG_COUNT := 8

var _long_dir := ""


func _run() -> void:
	_suite = "test_p4_ui_touch"
	for config in [[BASE, 1.0], [POCO, POCO_SCALE], [DESKTOP_16_9, 1.0]]:
		await _test_project_slider_and_taps(config[0], config[1])
		await _test_job_slider_respects_projects(config[0], config[1])
	# Prepared once; the tests below only plan (never seal) on it, so it stays unchanged.
	_long_dir = _dir_with_projects("touch_long", LONG_COUNT)
	for config in [[SHORT, 1.0], [SHORT_POCO, POCO_SCALE]]:
		await _test_vertical_gestures(config[0], config[1])
		await _test_fling_then_tap(config[0], config[1])
		await _test_tabs_and_editor_during_scroll(config[0], config[1])
	await _test_emulated_mouse_alone_does_nothing()
	await _test_desktop_wheel()
	await _test_confirm_dialog_touch()
	for config in [[BASE, 1.0], [POCO, POCO_SCALE], [DESKTOP_16_9, 1.0], [SMALL_16_9, 1.0], [SHORT, 1.0], [SHORT_POCO, POCO_SCALE], [SHORTEST, 1.0]]:
		await _test_layout(config[0], config[1], false)
	for config in [[BASE, 1.0], [POCO, POCO_SCALE], [SHORTEST, 1.0]]:
		await _test_layout(config[0], config[1], true)
	await _test_narrow_layout()
	await _test_safe_insets()
	_finish()


# --- Helpers ----------------------------------------------------------------------------

func _tag(view: Vector2, scale: float) -> String:
	return "%dx%d@%s" % [int(view.x), int(view.y), str(scale)]


func _open_projects(dir: String, view: Vector2, scale: float):
	var ui = await _mount(dir, null, view, scale)
	await _tap_node(ui, "NavProjects")
	return ui


func _touch_scroll(ui) -> ScrollScript:
	return _scroll(ui) as ScrollScript


func _bring_into_view(ui, control: Control) -> void:
	_scroll(ui).ensure_control_visible(control)
	await _frames(2)


## Short upward fling from the top of the page, starting on the passive action point card.
func _fling(ui, scale: float) -> void:
	_touch_scroll(ui).stop_inertia()
	_scroll(ui).scroll_vertical = 0
	await _frames(1)
	await _fling_from(ui, scale, "APCard")


## Short upward fling that starts on a passive node (card or label) on screen now.
func _fling_from(ui, scale: float, node_name: String) -> void:
	var start := _visible_point(ui, _node(ui, node_name) as Control)
	await _swipe(ui, start, Vector2(0, -14.0 * scale), 3, Vector2(0, -900.0 * scale))


func _tap_node_no_scroll(ui, node_name: String) -> void:
	await _tap(ui, _visible_point(ui, _node(ui, node_name) as Control))


## Scrolls a control into view and returns a vertical finger step (up when the page can
## still scroll down, otherwise down).
func _prepare_vertical(ui, control: Control, scale: float) -> Vector2:
	var scroll := _scroll(ui)
	scroll.ensure_control_visible(control)
	await _frames(2)
	var up := scroll.scroll_vertical + 60.0 * scale <= _max_scroll(ui)
	return Vector2(0, -16.0 * scale if up else 16.0 * scale)


## First control of the candidates with most of its area inside the scroll area and
## enabled right now.
func _visible_enabled(ui, candidates: Array) -> String:
	var scroll := _scroll(ui)
	for node_name in candidates:
		var control := _node(ui, node_name) as Control
		if control == null or not control.is_visible_in_tree() or bool(control.get("disabled")):
			continue
		var rect := control.get_global_rect()
		if rect.intersection(scroll.get_global_rect()).get_area() >= rect.get_area() * 0.9:
			return node_name
	return ""


func _ids() -> Array:
	var ids := []
	for i in LONG_COUNT:
		ids.append("project_%06d" % (i + 1))
	return ids


# --- Tests -------------------------------------------------------------------------------

## Planned-project slider drag, taps on -/+ and priority, exact field: each exactly once.
func _test_project_slider_and_taps(view: Vector2, scale: float) -> void:
	var tag := _tag(view, scale)
	var dir := _fresh_dir("slider_%d" % int(view.x))
	var ui = await _open_projects(dir, view, scale)
	await _tap_node(ui, "Plan_farm")
	_check_eq(_controller(ui).pending_changes().size(), 1, tag + ": one tap plans exactly one project")
	_check_eq(_controller(ui).get_action_points()["reserved"], 1, tag + ": one action point reserved")
	var bar = _node(ui, "Bar_new")
	await _bring_into_view(ui, bar)
	var rect: Rect2 = bar.get_global_rect()
	var y := rect.get_center().y
	var start := Vector2(rect.position.x + bar.x_of(0), y)
	var scroll_before := _scroll(ui).scroll_vertical
	await _swipe(ui, start, Vector2((bar.x_of(4) - bar.x_of(0)) / 10.0, 0), 10)
	_check_eq(_plan(ui)["commission_workers"], 4, tag + ": project slider drag stops at max workers")
	_check_eq(bar.hard_cap, 4, tag + ": bar knows the hard cap")
	_check_eq(_scroll(ui).scroll_vertical, scroll_before, tag + ": horizontal drag does not scroll")
	await _tap_node(ui, "ProjectsUndo")
	_check_eq(_plan(ui)["commission_workers"], 0, tag + ": the drag was one undo step")

	await _tap_node(ui, "Plus_new")
	_check_eq(_plan(ui)["commission_workers"], 1, tag + ": one tap on + edits exactly once")
	await _tap_node(ui, "Minus_new")
	_check_eq(_plan(ui)["commission_workers"], 0, tag + ": one tap on - edits exactly once")
	await _bring_into_view(ui, bar)
	rect = bar.get_global_rect()
	await _swipe(ui, Vector2(rect.position.x + bar.x_of(0), rect.get_center().y), Vector2(40.0 * scale, 6.0 * scale), 4)
	var wobble: int = _plan(ui)["commission_workers"]
	_check(wobble >= 1 and wobble <= 4, tag + ": wobbly horizontal drag edits the slider (%d)" % wobble)
	await _tap_node(ui, "ProjectsUndo")
	await _type_value(ui, "new", "3")
	_check_eq(_plan(ui)["commission_workers"], 3, tag + ": exact field")
	await _tap_node(ui, "Prio_new_high")
	_check_eq(_plan(ui)["commission_priority"], "high", tag + ": one tap sets the priority")
	_check(_node(ui, "Prio_new_high").get("selected") and not _node(ui, "Prio_new_normal").get("selected"), tag + ": priority shown as selected")

	# Desktop mouse drag and click; keyboard on the focused bar.
	var viewport: SubViewport = ui.get_parent()
	await _bring_into_view(ui, bar)
	rect = bar.get_global_rect()
	y = rect.get_center().y
	_push_motion(viewport, Vector2(rect.position.x + bar.x_of(3), y), Vector2.ZERO, false, false)
	_push_button(viewport, Vector2(rect.position.x + bar.x_of(3), y), true, false)
	_push_motion(viewport, Vector2(rect.position.x + bar.x_of(1), y), Vector2(-40, 0), true, false)
	_push_button(viewport, Vector2(rect.position.x + bar.x_of(1), y), false, false)
	await _frames(2)
	_check_eq(_plan(ui)["commission_workers"], 1, tag + ": real mouse drag sets 1")
	await _click_node(ui, "Plus_new")
	_check_eq(_plan(ui)["commission_workers"], 2, tag + ": real mouse click adds one")
	bar.grab_focus()
	await _key(ui, KEY_END)
	_check_eq(_plan(ui)["commission_workers"], 4, tag + ": End goes to the hard cap")
	await _key(ui, KEY_RIGHT)
	_check_eq(_plan(ui)["commission_workers"], 4, tag + ": arrow key cannot pass the hard cap")

	for node_name in ["Bar_new", "Minus_new", "Field_new", "Plus_new", "Prio_new_high", "Override_new", "Cancel_new", "Plan_quarry"]:
		var control := _node(ui, node_name) as Control
		await _bring_into_view(ui, control)
		_check(_on_screen(control.get_global_rect(), view), "%s: %s inside the viewport" % [tag, node_name])
		_check(control.size.y / scale >= 44.0, "%s: %s touch height >= 44 logical px" % [tag, node_name])
	await _unmount(ui)


## Job sliders stop at the adults left after jobs AND projects; nothing is moved.
func _test_job_slider_respects_projects(view: Vector2, scale: float) -> void:
	var tag := _tag(view, scale)
	var dir := _fresh_dir("shared_%d" % int(view.x))
	var ui = await _open_projects(dir, view, scale)
	await _tap_node(ui, "Plan_farm")
	await _type_value(ui, "new", "4")
	await _tap_node(ui, "NavPeople")
	var bar = _node(ui, "Bar_food")
	await _bring_into_view(ui, bar)
	var rect: Rect2 = bar.get_global_rect()
	await _swipe(ui, Vector2(rect.position.x + bar.x_of(8), rect.get_center().y), Vector2(45.0 * scale, 0), 10)
	_check_eq(_plan(ui)["assign_food"], 14, tag + ": food slider stops at 8 + 6 free (4 adults on the planned farm)")
	_check_eq(_plan(ui)["commission_workers"], 4, tag + ": project workers untouched by the job drag")
	await _tap_node(ui, "NavProjects")
	_check(_disabled(ui, "Plus_new"), tag + ": no free adult left for the project")
	await _tap_node(ui, "Minus_new")
	await _tap_node(ui, "NavPeople")
	_check_eq(_node(ui, "Bar_food").hard_cap, 15, tag + ": freeing a project worker raises the job limit")
	_check_eq(_plan(ui)["assign_food"], 14, tag + ": and moves nobody automatically")
	await _unmount(ui)


func _test_vertical_gestures(view: Vector2, scale: float) -> void:
	var tag := _tag(view, scale)
	var ui = await _open_projects(_long_dir, view, scale)
	_check(_max_scroll(ui) > 60, tag + ": Projects page scrolls at this height (%d)" % _max_scroll(ui))
	var viewport: SubViewport = ui.get_parent()
	var scroll := _scroll(ui)
	var before: Dictionary = _plan(ui)
	var ids := _ids()
	# Swipes starting ON each kind of control: the page scrolls and nothing is edited,
	# no editor and no dialog opens.
	for node_name in ["Plus_" + ids[1], "Bar_" + ids[2], "Field_" + ids[0], "Prio_%s_high" % ids[3], "Override_" + ids[4],
			"Cancel_" + ids[5], "Pause_" + ids[6], "Plan_farm", "Minus_" + ids[7]]:
		var control := _node(ui, node_name) as Control
		var step := await _prepare_vertical(ui, control, scale)
		var from := scroll.scroll_vertical
		await _swipe(ui, _visible_point(ui, control), step, 3)
		_check(scroll.scroll_vertical != from, "%s: vertical swipe on %s scrolls the page" % [tag, node_name])
		_check_eq(_plan(ui), before, "%s: vertical swipe on %s edits nothing" % [tag, node_name])
		_check(not _visible(ui, "ConfirmOverlay"), "%s: no dialog after a swipe on %s" % [tag, node_name])
		_check(not _visible(ui, "Edit_" + ids[0]), "%s: no editor after a swipe on %s" % [tag, node_name])
		_check(not _controller(ui).can_undo(), "%s: no undo entry after a swipe on %s" % [tag, node_name])
	_check(not (viewport.gui_get_focus_owner() is LineEdit), tag + ": no soft keyboard focus during scrolling")

	# Vertical drag on a project bar locks "v" and edits nothing on release.
	var bar = _node(ui, "Bar_" + ids[1])
	var step2 := await _prepare_vertical(ui, bar, scale)
	var point: Vector2 = _visible_point(ui, bar)
	await _swipe(ui, point, step2, 3, Vector2.ZERO, false)
	_check_eq(bar.gesture_lock(), "v", tag + ": vertical gesture handed to the page")
	var finger := point + step2 * 3.0
	_push_touch(viewport, finger, false)
	_push_button(viewport, finger, false, true)
	await _frames(2)
	_check_eq(_plan(ui), before, tag + ": releasing a vertical drag over the bar edits nothing")
	await _unmount(ui)


func _test_fling_then_tap(view: Vector2, scale: float) -> void:
	var tag := _tag(view, scale)
	var ui = await _open_projects(_long_dir, view, scale)
	var scroll := _scroll(ui)
	var touch_scroll := _touch_scroll(ui)
	await _fling(ui, scale)
	_check(touch_scroll.is_inertia_active(), tag + ": fling starts")
	var at_release := scroll.scroll_vertical
	for i in 20:
		touch_scroll.step_inertia(1.0 / 60.0)
	_check(scroll.scroll_vertical > at_release, tag + ": momentum keeps scrolling in the swipe direction")

	var ids := _ids()
	var plus_candidates := []
	var prio_candidates := []
	for id in ids:
		plus_candidates.append("Plus_" + id)
		prio_candidates.append("Prio_%s_high" % id)
	for candidates in [plus_candidates, prio_candidates]:
		# Position a real enabled project control just below the visible center,
		# so it remains on-screen after the short upward fling at any height.
		touch_scroll.stop_inertia()
		var control := _node(ui, candidates[0]) as Control
		await _bring_into_view(ui, control)
		var desired_y := scroll.get_global_rect().get_center().y + 42.0 * scale
		scroll.scroll_vertical += roundi(control.get_global_rect().get_center().y - desired_y)
		await _frames(2)
		var before_fling: Dictionary = _plan(ui)
		await _fling_from(ui, scale, candidates[0])
		_check_eq(_plan(ui), before_fling, tag + ": vertical fling starting on a project control edits nothing")
		_check(touch_scroll.is_inertia_active(), tag + ": fling running")
		var target := _visible_enabled(ui, candidates)
		_check(target != "", tag + ": a project control is on screen during the fling")
		if target == "":
			continue
		var before: Dictionary = _plan(ui)
		await _tap_node_no_scroll(ui, target)
		_check(not touch_scroll.is_inertia_active(), tag + ": the touch stops the fling")
		_check_eq(_plan(ui), before, tag + ": the touch that stopped the fling did not activate " + target)
		await _tap_node_no_scroll(ui, target)
		_check_eq(_changes_after(before, _plan(ui)), 1, tag + ": the next tap on %s edits exactly once" % target)
		await _tap_node(ui, "ProjectsUndo")
	await _unmount(ui)


func _changes_after(before: Dictionary, after: Dictionary) -> int:
	var count := 0
	for id in after:
		if before.get(id) != after[id]:
			count += 1
	return count


func _test_tabs_and_editor_during_scroll(view: Vector2, scale: float) -> void:
	var tag := _tag(view, scale)
	var ui = await _open_projects(_long_dir, view, scale)
	var ids := _ids()
	var scroll := _scroll(ui)
	var touch_scroll := _touch_scroll(ui)
	await _tap_node(ui, "Plus_" + ids[1])
	var planned: Dictionary = _plan(ui)
	_check_eq(planned[ids[1] + "_workers"], 1, tag + ": a planned change before scrolling")
	await _fling(ui, scale)
	_check(touch_scroll.is_inertia_active(), tag + ": fling running before the tab switch")
	ui.show_tab(3)
	_check(not touch_scroll.is_inertia_active(), tag + ": no inertia carried into the next tab")
	await _frames(3)
	_check_eq(scroll.scroll_vertical, 0, tag + ": new tab starts at the top and stays there")
	await _tap_node(ui, "NavProjects")
	await _fling(ui, scale)
	await _tap_node(ui, "NavProjects")
	_check(not touch_scroll.is_inertia_active() and scroll.scroll_vertical == 0, tag + ": nav tap stops the fling and resets the scroll")
	_check_eq(_plan(ui), planned, tag + ": navigation, flings and scrolling keep the modified plan")

	# An open number editor closes when the user starts scrolling elsewhere.
	await _tap_node(ui, "Field_" + ids[0])
	_check(_visible(ui, "Edit_" + ids[0]), tag + ": deliberate tap opens the editor")
	await _swipe(ui, _visible_point(ui, _node(ui, "Title_" + ids[0]) as Control), Vector2(0, -16.0 * scale), 3)
	_check(not _visible(ui, "Edit_" + ids[0]), tag + ": scrolling closes the editor (and the soft keyboard)")
	_check_eq(_plan(ui), planned, tag + ": unchanged value stays")
	await _unmount(ui)


## Emulated mouse events without their touch events must not activate anything.
func _test_emulated_mouse_alone_does_nothing() -> void:
	var dir := _fresh_dir("emulated")
	var ui = await _open_projects(dir, BASE, 1.0)
	var viewport: SubViewport = ui.get_parent()
	var control := _node(ui, "Plan_farm") as Control
	await _bring_into_view(ui, control)
	var point := _visible_point(ui, control)
	_push_motion(viewport, point, Vector2.ZERO, false, true)
	_push_button(viewport, point, true, true)
	_push_button(viewport, point, false, true)
	await _frames(2)
	_check(_controller(ui).get_pending_commission().is_empty(), "emulated mouse events alone do not plan a project")
	await _tap(ui, point)
	_check_eq(_controller(ui).get_pending_commission().get("kind", ""), "farm", "a real tap plans it once")
	var plus := _node(ui, "Plus_new") as Control
	await _bring_into_view(ui, plus)
	point = _visible_point(ui, plus)
	_push_motion(viewport, point, Vector2.ZERO, false, true)
	_push_button(viewport, point, true, true)
	_push_button(viewport, point, false, true)
	await _frames(2)
	_check_eq(_plan(ui)["commission_workers"], 0, "emulated mouse alone does not add a worker")
	await _tap(ui, point)
	_check_eq(_plan(ui)["commission_workers"], 1, "a real tap adds exactly one")
	await _unmount(ui)


func _test_desktop_wheel() -> void:
	var ui = await _open_projects(_long_dir, SHORT, 1.0)
	var scroll := _scroll(ui)
	var before: Dictionary = _plan(ui)
	await _wheel_down(ui, _visible_point(ui, _node(ui, "APCard") as Control))
	_check(scroll.scroll_vertical > 0, "wheel over a passive card scrolls")
	var target := _visible_enabled(ui, ["Plus_project_000001", "Plus_project_000002", "Plus_project_000003", "Plan_farm"])
	if target != "":
		var from := scroll.scroll_vertical
		await _wheel_down(ui, _visible_point(ui, _node(ui, target) as Control))
		_check(scroll.scroll_vertical > from or scroll.scroll_vertical == _max_scroll(ui), "wheel over a button still scrolls the page")
	_check_eq(_plan(ui), before, "wheel does not press buttons")
	await _unmount(ui)


## The planned-cancel dialog: a swipe over its button does not confirm; back closes it.
func _test_confirm_dialog_touch() -> void:
	var ui = await _open_projects(_long_dir, BASE, 1.0)
	var id: String = _ids()[0]
	await _tap_node(ui, "Cancel_" + id)
	_check(_visible(ui, "ConfirmOverlay"), "cancel asks first")
	var ok := _node(ui, "ConfirmOk") as Control
	await _swipe(ui, ok.get_global_rect().get_center(), Vector2(0, 16), 3)
	_check(_visible(ui, "ConfirmOverlay") and _plan(ui)[id + "_cancel"] == false, "a swipe over Confirm does not confirm")
	ui.go_back()
	await _frames(2)
	_check(not _visible(ui, "ConfirmOverlay") and _plan(ui)[id + "_cancel"] == false, "back closes the dialog without cancelling")
	await _tap_and_answer(ui, "Cancel_" + id, true)
	_check(_plan(ui)[id + "_cancel"], "a deliberate tap on Confirm plans the cancel")
	_check_eq(_controller(ui).get_baseline().projects.size(), LONG_COUNT, "planned only: nothing removed before Seal")
	await _unmount(ui)


## Chrome and content fit the viewport at every size; five tabs stay in the fixed rail
## without overlap; fixed actions are never off screen; targets stay large.
func _test_layout(view: Vector2, scale: float, long_list: bool) -> void:
	var tag := _tag(view, scale) + (" long list" if long_list else "")
	var dir := _long_dir if long_list else _fresh_dir("layout_%d_%d" % [int(view.x), int(view.y)])
	var ui = await _mount(dir, null, view, scale)
	_check_eq(ui.is_compact_layout(), view.y / scale < 500.0, tag + ": compact below 500 logical px of height")
	_check_eq(ui.is_tiny_layout(), view.y / scale < 400.0, tag + ": tiny below 400 logical px of height")
	for nav in NAVS:
		await _tap_node(ui, nav)
		if nav == "NavProjects" and not long_list:
			await _tap_node(ui, "Plan_quarry")  # show the planned-project card too
		for node_name in ["TopBar", "NavRail", "Scroll"]:
			_check(_on_screen((_node(ui, node_name) as Control).get_global_rect(), view), "%s/%s: %s inside the viewport" % [tag, nav, node_name])
		_check_eq(_fixed_off_screen(ui, view), PackedStringArray(), "%s/%s: no fixed action off screen" % [tag, nav])
		var previous: Rect2 = Rect2()
		for i in NAVS.size():
			var button := _node(ui, NAVS[i]) as Control
			var rect := button.get_global_rect()
			_check(rect.size.y / scale >= 44.0, "%s/%s: %s height >= 44 logical px (%d)" % [tag, nav, NAVS[i], int(rect.size.y / scale)])
			_check(button.size.x >= button.get_combined_minimum_size().x - 0.5, "%s/%s: %s label fits" % [tag, nav, NAVS[i]])
			if i > 0:
				_check(rect.position.y >= previous.end.y - 0.5, "%s/%s: %s does not overlap the tab above" % [tag, nav, NAVS[i]])
			previous = rect
		var pages := _node(ui, "Pages") as Control
		var scroll := _scroll(ui)
		_check(pages.get_combined_minimum_size().x <= scroll.size.x + 1.0, "%s/%s: page content fits horizontally (%d <= %d)" % [tag, nav, int(pages.get_combined_minimum_size().x), int(scroll.size.x)])
		_check(scroll.size.y / scale >= 80.0, "%s/%s: scroll area stays usable (%d logical px)" % [tag, nav, int(scroll.size.y / scale)])
		if nav == "NavOverview":
			_check(_on_screen((_node(ui, "SealBar") as Control).get_global_rect(), view), "%s: Seal bar inside the viewport" % tag)
			_check(_visible(ui, "SealButton"), tag + ": Seal reachable")
		var top := _node(ui, "TopBar") as Control
		_check(top.size.y / scale <= 92.0, "%s/%s: header stays compact (%d)" % [tag, nav, int(top.size.y / scale)])
		_check(_on_screen((_node(ui, "APChip") as Control).get_global_rect(), view), "%s/%s: action point chip on screen" % [tag, nav])
	if long_list:
		await _tap_node(ui, "NavProjects")
		_check(_max_scroll(ui) > 0, tag + ": the long project list scrolls")
		var last := _node(ui, "Plus_project_%06d" % LONG_COUNT) as Control
		await _bring_into_view(ui, last)
		_check(_scroll(ui).get_global_rect().grow(1.0).encloses(last.get_global_rect()), tag + ": the last project's controls can be scrolled into view")
	await _unmount(ui)


func _test_narrow_layout() -> void:
	var dir := _fresh_dir("narrow")
	var ui = await _mount(dir, null, NARROW, 1.0)
	_check(ui.is_narrow_layout(), "880 px wide is the narrow layout")
	_check_eq((_node(ui, "OverviewColumns") as GridContainer).columns, 1, "overview stacks in one column")
	_check_eq((_node(ui, "ProjectsTop") as GridContainer).columns, 1, "projects header stacks in one column")
	await _tap_node(ui, "NavProjects")
	await _tap_node(ui, "Plan_farm")
	for nav in NAVS:
		await _tap_node(ui, nav)
		for node_name in ["TopBar", "NavRail", "Scroll"]:
			_check(_on_screen((_node(ui, node_name) as Control).get_global_rect(), NARROW), "narrow/%s: %s inside the viewport" % [nav, node_name])
		var pages := _node(ui, "Pages") as Control
		_check(pages.get_combined_minimum_size().x <= _scroll(ui).size.x + 1.0, "narrow/%s: page fits horizontally" % nav)
		_check_eq(_fixed_off_screen(ui, NARROW), PackedStringArray(), "narrow/%s: no fixed action off screen" % nav)
	await _unmount(ui)


## Cutout / navigation-bar insets keep all chrome and fixed actions out of the unsafe margins.
func _test_safe_insets() -> void:
	for config in [[BASE, 1.0, Vector4(48, 20, 60, 24)], [POCO, POCO_SCALE, Vector4(48, 20, 60, 24)]]:
		var view: Vector2 = config[0]
		var scale: float = config[1]
		var insets: Vector4 = config[2]
		var tag := _tag(view, scale)
		var dir := _fresh_dir("insets_%d" % int(view.x))
		var ui = await _mount(dir, null, view, scale, insets)
		var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale)
		for nav in NAVS:
			await _tap_node(ui, nav)
			for node_name in ["TopBar", "NavRail", "Scroll", "SealBar"]:
				var control := _node(ui, node_name) as Control
				if control.is_visible_in_tree():
					_check(safe.grow(0.6).encloses(control.get_global_rect()), "%s/%s: %s inside the safe area" % [tag, nav, node_name])
			for button_name in NAVS:
				_check(safe.grow(0.6).encloses((_node(ui, button_name) as Control).get_global_rect()), "%s/%s: %s inside the safe area" % [tag, nav, button_name])
		_check_eq(ui.layout_report()["insets"], insets, tag + ": layout report names the insets")
		await _unmount(ui)
