extends "res://tests/p3_ui_test_base.gd"
## Touch, scroll and layout tests of the P3 game UI.
##
##   godot --headless --path . --script res://tests/test_p3_ui_touch.gd
##
## Real engine ScreenTouch / ScreenDrag events PAIRED with the emulated mouse events
## Android adds, pushed into a SubViewport (see p3_ui_test_base.gd; not hardware
## Android verification). Sizes: 1280x590, POCO 2772x1280 at ui scale 2.166 (logical
## 1280x591), desktop 1600x900, plus short heights (1280x380, POCO-wide 2772x760,
## 1280x330) where the page really scrolls. The accepted TouchScrollContainer
## (tests/test_touch_momentum.gd) is reused unchanged through p3_scroll_container.gd.
## Exit code 0 when every check passes, 1 otherwise.

const SHORT := Vector2(1280, 380)
const SHORT_POCO := Vector2(2772, 760)
const SHORTEST := Vector2(1280, 330)
const NARROW := Vector2(880, 420)
const SMALL_16_9 := Vector2(960, 540)


func _run() -> void:
	_suite = "test_p3_ui_touch"
	for config in [[BASE, 1.0], [POCO, POCO_SCALE], [DESKTOP_16_9, 1.0]]:
		await _test_slider_and_taps(config[0], config[1])
	for config in [[SHORT, 1.0], [SHORT_POCO, POCO_SCALE]]:
		await _test_vertical_gestures(config[0], config[1])
		await _test_fling_then_tap(config[0], config[1])
		await _test_tabs_and_editor_during_scroll(config[0], config[1])
	await _test_emulated_mouse_alone_does_nothing()
	await _test_desktop_wheel()
	for config in [[BASE, 1.0], [POCO, POCO_SCALE], [DESKTOP_16_9, 1.0], [SMALL_16_9, 1.0], [SHORT, 1.0], [SHORT_POCO, POCO_SCALE], [SHORTEST, 1.0]]:
		await _test_layout(config[0], config[1])
	await _test_narrow_layout()
	await _test_safe_insets()
	_finish()


# --- Helpers ----------------------------------------------------------------------------

func _open_people(view: Vector2, ui_scale: float, tag: String):
	var dir := _fresh_dir("touch_%s_%d" % [tag, int(view.x)])
	var ui = await _mount(dir, null, view, ui_scale)
	await _tap_node(ui, "NavPeople")
	return ui


func _touch_scroll(ui) -> ScrollScript:
	return _scroll(ui) as ScrollScript


## A stepper button with most of its area inside the scroll area right now.
func _visible_stepper(ui) -> String:
	var scroll := _scroll(ui)
	for stepper in ["Plus_food", "Plus_wood", "Plus_stone"]:
		var control := _node(ui, stepper) as Control
		var rect := control.get_global_rect()
		var shown := rect.intersection(scroll.get_global_rect())
		if shown.get_area() >= rect.get_area() * 0.9 and not bool(control.get("disabled")):
			return stepper
	return ""


## Short upward fling that starts on a passive card at the top of the page.
func _fling(ui, scale: float) -> void:
	var start := _visible_point(ui, _node(ui, "GroupsCard") as Control)
	await _swipe(ui, start, Vector2(0, -14.0 * scale), 3, Vector2(0, -900.0 * scale))


## Tap at the current on-screen position of a control without scrolling it into view.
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


# --- Tests -------------------------------------------------------------------------------

## Horizontal slider drag, tap on the bar, taps on steppers: each exactly once, at all
## three required sizes, with paired emulated mouse events.
func _test_slider_and_taps(view: Vector2, scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view.x), int(view.y), str(scale)]
	var ui = await _open_people(view, scale, "slider")
	var bar = _node(ui, "Bar_food")
	var rect: Rect2 = bar.get_global_rect()
	var y := rect.get_center().y
	var start := Vector2(rect.position.x + bar.x_of(8), y)

	await _tap_node(ui, "Plus_wood")
	_check_eq(_plan(ui)["assign_wood"], 5, tag + ": one tap on + edits exactly once")
	await _tap_node(ui, "Minus_wood")
	_check_eq(_plan(ui)["assign_wood"], 4, tag + ": one tap on - edits exactly once")

	await _swipe(ui, start, Vector2(45.0 * scale, 0), 10)
	_check_eq(_plan(ui)["assign_food"], 18, tag + ": slider drag stops at the hard cap")
	_check_eq(bar.hard_cap, 18, tag + ": bar knows the hard cap")
	_check_eq(_scroll(ui).scroll_vertical, 0, tag + ": horizontal drag does not scroll")
	await _tap_node(ui, "UndoButton")
	await _tap_node(ui, "UndoButton")
	await _tap_node(ui, "UndoButton")
	_check_eq(_plan(ui)["assign_food"], 8, tag + ": the drag was one undo step")
	_check_eq(_plan(ui)["assign_wood"], 4, tag + ": stepper edits were one undo step each")
	_check_eq(_controller(ui).pending_changes().size(), 0, tag + ": back at the saved values")

	# A slightly wobbly horizontal drag still belongs to the slider.
	await _swipe(ui, start, Vector2(40.0 * scale, 6.0 * scale), 4)
	var wobble: int = _plan(ui)["assign_food"]
	_check(wobble > 8 and wobble <= 18, tag + ": wobbly horizontal drag edits the slider (%d)" % wobble)
	_check_eq(_scroll(ui).scroll_vertical, 0, tag + ": and does not scroll the page")
	await _tap_node(ui, "UndoButton")

	# Exact number field.
	await _type_job(ui, "food", "13")
	_check_eq(_plan(ui)["assign_food"], 13, tag + ": precise field")
	_check_eq(_text(ui, "Output_food"), "+26", tag + ": output updated")
	_check_eq(_controller(ui).get_forecast().get_closing_stocks()["food"], 60 + 26 - 12, tag + ": exact forecast update")
	for node_name in ["Bar_food", "Minus_food", "Field_food", "Plus_food"]:
		var control := _node(ui, node_name) as Control
		_check(_on_screen(control.get_global_rect(), view), "%s: %s inside the viewport" % [tag, node_name])
		_check(control.size.y / scale >= 44.0, "%s: %s touch height >= 44 logical px" % [tag, node_name])
	await _unmount(ui)


func _test_vertical_gestures(view: Vector2, scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view.x), int(view.y), str(scale)]
	var ui = await _open_people(view, scale, "vertical")
	_check(_max_scroll(ui) > 60, tag + ": People page scrolls at this height (%d)" % _max_scroll(ui))
	var viewport: SubViewport = ui.get_parent()
	var scroll := _scroll(ui)
	var before: Dictionary = _plan(ui)

	# Swipe starting ON a stepper, the slider, the number field: the page scrolls,
	# nothing is edited, no editor opens.
	for node_name in ["Plus_wood", "Bar_food", "Field_food", "Minus_stone"]:
		var control := _node(ui, node_name) as Control
		var step := await _prepare_vertical(ui, control, scale)
		var from := scroll.scroll_vertical
		await _swipe(ui, _visible_point(ui, control), step, 3)
		_check(scroll.scroll_vertical != from, "%s: vertical swipe on %s scrolls the page" % [tag, node_name])
		_check_eq(_plan(ui), before, "%s: vertical swipe on %s edits nothing" % [tag, node_name])
		_check(not _visible(ui, "Edit_food"), "%s: no editor after a swipe on %s" % [tag, node_name])
		_check(not _controller(ui).can_undo(), "%s: no undo entry after a swipe on %s" % [tag, node_name])
	_check(not (viewport.gui_get_focus_owner() is LineEdit), tag + ": no soft keyboard focus during scrolling")

	# Vertical drag on the bar locks "v" while the finger is down and edits nothing on release.
	var bar = _node(ui, "Bar_wood")
	var step2 := await _prepare_vertical(ui, bar, scale)
	var point: Vector2 = _visible_point(ui, bar)
	await _swipe(ui, point, step2, 3, Vector2.ZERO, false)
	_check_eq(bar.gesture_lock(), "v", tag + ": vertical gesture handed to the page")
	var finger := point + step2 * 3.0
	_push_touch(viewport, finger, false)
	_push_button(viewport, finger, false, true)
	await _frames(2)
	_check_eq(_plan(ui), before, tag + ": releasing a vertical drag over the bar edits nothing")
	_check_eq(bar.gesture_lock(), "", tag + ": gesture state reset after release")
	await _unmount(ui)


func _test_fling_then_tap(view: Vector2, scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view.x), int(view.y), str(scale)]
	var ui = await _open_people(view, scale, "fling")
	var scroll := _scroll(ui)
	var touch_scroll := _touch_scroll(ui)
	scroll.scroll_vertical = 0
	await _frames(1)
	await _fling(ui, scale)
	_check(touch_scroll.is_inertia_active(), tag + ": fling starts")
	var at_release := scroll.scroll_vertical
	for i in 20:
		touch_scroll.step_inertia(1.0 / 60.0)
	_check(scroll.scroll_vertical > at_release, tag + ": momentum keeps scrolling in the swipe direction")

	# Restart a fling and stop it with a touch on a stepper: that touch only stops the page.
	touch_scroll.stop_inertia()
	scroll.scroll_vertical = 0
	await _frames(1)
	await _fling(ui, scale)
	_check(touch_scroll.is_inertia_active(), tag + ": second fling running")
	var stepper := _visible_stepper(ui)
	_check(stepper != "", tag + ": a stepper is on screen during the fling")
	if stepper != "":
		var job := stepper.trim_prefix("Plus_")
		var value: int = _plan(ui)["assign_" + job]
		await _tap_node_no_scroll(ui, stepper)
		_check(not touch_scroll.is_inertia_active(), tag + ": the touch stops the fling")
		_check_eq(_plan(ui)["assign_" + job], value, tag + ": the touch that stopped the fling did not edit " + job)
		await _tap_node_no_scroll(ui, stepper)
		_check_eq(_plan(ui)["assign_" + job], value + 1, tag + ": the next tap edits exactly once")

	# Same for the slider track: stopping a fling on the bar does not set the value.
	touch_scroll.stop_inertia()
	scroll.scroll_vertical = 0
	await _frames(1)
	await _fling(ui, scale)
	if touch_scroll.is_inertia_active():
		var bar = _node(ui, "Bar_wood")
		var rect: Rect2 = bar.get_global_rect()
		if rect.intersection(scroll.get_global_rect()).get_area() >= rect.get_area() * 0.9:
			var wood_before: int = _plan(ui)["assign_wood"]
			await _tap(ui, Vector2(rect.position.x + bar.x_of(9), rect.get_center().y))
			_check_eq(_plan(ui)["assign_wood"], wood_before, tag + ": a touch on the bar that stopped a fling sets nothing")
			await _tap(ui, Vector2(rect.position.x + bar.x_of(9), rect.get_center().y))
			_check_eq(_plan(ui)["assign_wood"], 9, tag + ": the next tap on the bar sets the tapped value")
	await _unmount(ui)


func _test_tabs_and_editor_during_scroll(view: Vector2, scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view.x), int(view.y), str(scale)]
	var ui = await _open_people(view, scale, "tabs")
	var scroll := _scroll(ui)
	var touch_scroll := _touch_scroll(ui)
	await _fling(ui, scale)
	_check(touch_scroll.is_inertia_active(), tag + ": fling running before the tab switch")
	ui.show_tab(2)
	_check(not touch_scroll.is_inertia_active(), tag + ": no inertia carried into the next tab")
	await _frames(3)
	_check_eq(scroll.scroll_vertical, 0, tag + ": new tab starts at the top and stays there")
	await _tap_node(ui, "NavPeople")
	await _fling(ui, scale)
	await _tap_node(ui, "NavPeople")
	_check(not touch_scroll.is_inertia_active() and scroll.scroll_vertical == 0, tag + ": nav tap stops the fling and resets the scroll")

	# An open number editor closes when the user starts scrolling elsewhere.
	await _tap_node(ui, "Field_food")
	_check(_visible(ui, "Edit_food"), tag + ": deliberate tap opens the editor")
	await _swipe(ui, _visible_point(ui, _node(ui, "GroupsCard") as Control), Vector2(0, -16.0 * scale), 3)
	_check(not _visible(ui, "Edit_food"), tag + ": scrolling closes the editor (and the soft keyboard)")
	_check_eq(_plan(ui)["assign_food"], 8, tag + ": untouched value stays")
	_check(not _controller(ui).can_undo(), tag + ": no undo entry from an unchanged editor")
	await _unmount(ui)


## Emulated mouse events without their touch events must not activate anything: the
## touch half is the only path, so a real tap (both halves) can never fire twice.
func _test_emulated_mouse_alone_does_nothing() -> void:
	var ui = await _open_people(BASE, 1.0, "emulated")
	var viewport: SubViewport = ui.get_parent()
	var point := _visible_point(ui, _node(ui, "Plus_wood") as Control)
	_push_motion(viewport, point, Vector2.ZERO, false, true)
	_push_button(viewport, point, true, true)
	_push_button(viewport, point, false, true)
	await _frames(2)
	_check_eq(_plan(ui)["assign_wood"], 4, "emulated mouse events alone do not activate a button")
	await _tap(ui, point)
	_check_eq(_plan(ui)["assign_wood"], 5, "a real tap (touch + emulated halves) activates once")
	await _click_node(ui, "Plus_wood")
	_check_eq(_plan(ui)["assign_wood"], 6, "a real mouse click activates once")
	await _unmount(ui)


func _test_desktop_wheel() -> void:
	var ui = await _open_people(SHORT, 1.0, "wheel")
	var scroll := _scroll(ui)
	await _wheel_down(ui, _visible_point(ui, _node(ui, "GroupsCard") as Control))
	_check(scroll.scroll_vertical > 0, "wheel over a passive card scrolls")
	scroll.scroll_vertical = 0
	await _frames(1)
	await _wheel_down(ui, _visible_point(ui, _node(ui, "Plus_wood") as Control))
	_check(scroll.scroll_vertical > 0, "wheel over a button still scrolls the page")
	_check_eq(_plan(ui)["assign_wood"], 4, "wheel does not press buttons")
	await _unmount(ui)


## Chrome and content fit the viewport at every size; interactive targets stay large.
func _test_layout(view: Vector2, scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view.x), int(view.y), str(scale)]
	var dir := _fresh_dir("layout_%d_%d" % [int(view.x), int(view.y)])
	var ui = await _mount(dir, null, view, scale)
	_check_eq(ui.is_compact_layout(), view.y / scale < 500.0, tag + ": compact below 500 logical px of height")
	for nav in ["NavOverview", "NavPeople", "NavEconomy", "NavDebug"]:
		await _tap_node(ui, nav)
		for node_name in ["TopBar", "NavRail", "Scroll"]:
			_check(_on_screen((_node(ui, node_name) as Control).get_global_rect(), view), "%s/%s: %s inside the viewport" % [tag, nav, node_name])
		var pages := _node(ui, "Pages") as Control
		var scroll := _scroll(ui)
		_check(pages.get_combined_minimum_size().x <= scroll.size.x + 1.0, "%s/%s: page content fits horizontally (%d <= %d)" % [tag, nav, int(pages.get_combined_minimum_size().x), int(scroll.size.x)])
		_check(scroll.size.y / scale >= 80.0, "%s/%s: scroll area stays usable (%d logical px)" % [tag, nav, int(scroll.size.y / scale)])
		if nav == "NavOverview":
			_check(_on_screen((_node(ui, "SealBar") as Control).get_global_rect(), view), "%s: Seal bar inside the viewport" % tag)
			_check(_visible(ui, "SealButton"), tag + ": Seal reachable")
		var top := _node(ui, "TopBar") as Control
		_check(top.size.y / scale <= 92.0, "%s/%s: header stays compact (%d)" % [tag, nav, int(top.size.y / scale)])
	await _tap_node(ui, "NavPeople")
	for node_name in ["Bar_food", "Minus_food", "Field_food", "Plus_food", "UndoButton", "ResetButton"]:
		var control := _node(ui, node_name) as Control
		_check(control.size.y / scale >= 44.0, "%s: %s touch height" % [tag, node_name])
	await _unmount(ui)


func _test_narrow_layout() -> void:
	var dir := _fresh_dir("narrow")
	var ui = await _mount(dir, null, NARROW, 1.0)
	_check(ui.is_narrow_layout(), "880 px wide is the narrow layout")
	_check_eq((_node(ui, "OverviewColumns") as GridContainer).columns, 1, "overview stacks in one column")
	for node_name in ["TopBar", "NavRail", "Scroll", "SealBar"]:
		_check(_on_screen((_node(ui, node_name) as Control).get_global_rect(), NARROW), "narrow: %s inside the viewport" % node_name)
	await _unmount(ui)


## Cutout / navigation-bar insets keep all chrome out of the unsafe margins.
func _test_safe_insets() -> void:
	for config in [[BASE, 1.0, Vector4(48, 20, 60, 24)], [POCO, POCO_SCALE, Vector4(48, 20, 60, 24)]]:
		var view: Vector2 = config[0]
		var scale: float = config[1]
		var insets: Vector4 = config[2]
		var tag := "%dx%d@%s" % [int(view.x), int(view.y), str(scale)]
		var dir := _fresh_dir("insets_%d" % int(view.x))
		var ui = await _mount(dir, null, view, scale, insets)
		var safe := Rect2(insets.x * scale, insets.y * scale, view.x - (insets.x + insets.z) * scale, view.y - (insets.y + insets.w) * scale)
		for node_name in ["TopBar", "NavRail", "Scroll", "SealBar"]:
			var rect := (_node(ui, node_name) as Control).get_global_rect()
			_check(safe.grow(0.6).encloses(rect), "%s: %s %s inside the safe area %s" % [tag, node_name, rect, safe])
		_check_eq(ui.layout_report()["insets"], insets, tag + ": layout report names the insets")
		await _unmount(ui)
