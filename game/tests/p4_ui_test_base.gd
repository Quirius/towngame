extends SceneTree
## Shared harness of the P4 UI suites (tests/test_p4_ui_flow.gd, tests/test_p4_ui_touch.gd);
## the same input pattern as tests/p3_ui_test_base.gd, over ui/p4_main.tscn.
##
## Input fidelity. Everything is pushed into a SubViewport with push_input():
##  * Taps and swipes are real InputEventScreenTouch / InputEventScreenDrag events
##    PAIRED with the InputEventMouseButton / InputEventMouseMotion events that
##    Android emulates from touch (device = InputEvent.DEVICE_ID_EMULATION), in the
##    order Godot emits them (touch, then emulated mouse). push_input() on a viewport
##    does not run the engine's own touch->mouse emulation, so the emulated half is
##    synthesised here. The controls act on the touch half only, so every tap must
##    edit exactly once.
##  * Desktop checks use real (device 0) mouse clicks, drags and wheel events.
##  * Nothing calls activated.emit() or sets values directly: every check goes through
##    the viewport and the controls' own gui_input. Controller calls are used only to
##    PREPARE a situation (custom starting save, earlier sealed months) and to READ
##    the plan, never instead of a tap under test.
## This is NOT hardware Android verification: no emulator, device, IME or touchscreen.
##
## Sizes. A SubViewport has no project stretch, so "scaled" cases use ui_scale: the
## UI lays out in size / ui_scale logical pixels exactly like canvas_items stretch
## does (POCO 2772x1280 at scale 2.166 is logical 1280x591).
##
## Custom starting saves are written as a P4 generation 0 (month 1) with the real
## P4 codec into the throwaway test directory, exactly like tests/test_p4_persistence.gd.

const MainScene := preload("res://ui/p4_main.tscn")
const ControllerScript := preload("res://app/p4_month_controller.gd")
const StateScript := preload("res://domain/p4_month_state.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const CodecScript := preload("res://persistence/p4_generation_codec.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")
const ScrollScript := preload("res://ui/p3_scroll_container.gd")

const TEST_ROOT := "user://p4_ui_tests"
const BASE := Vector2(1280, 590)
const POCO := Vector2(2772, 1280)
const POCO_SCALE := 2.166
const DESKTOP_16_9 := Vector2(1600, 900)
const RESOURCES: Array[String] = ["food", "wood", "stone", "coin"]
const P1 := "project_000001"
const P2 := "project_000002"

var _checks := 0
var _failures := 0
var _quit_calls := 0
var _suite := "p4_ui"


func _initialize() -> void:
	_run.call_deferred()


## Overridden by each suite.
func _run() -> void:
	_finish()


func _finish() -> void:
	_remove_tree(TEST_ROOT)
	print("%s: %d checks, %d failures" % [_suite, _checks, _failures])
	quit(0 if _failures == 0 else 1)


# --- Checks ----------------------------------------------------------------------

func _check(condition: bool, label: String) -> void:
	_checks += 1
	if not condition:
		_failures += 1
		printerr("FAIL: " + label)


func _check_eq(actual: Variant, expected: Variant, label: String) -> void:
	_checks += 1
	if actual != expected:
		_failures += 1
		printerr("FAIL: %s\n  expected: %s\n  actual:   %s" % [label, expected, actual])


func _check_has(text: String, fragment: String, label: String) -> void:
	_checks += 1
	if not text.contains(fragment):
		_failures += 1
		printerr("FAIL: %s\n  expected to contain: %s\n  actual: %s" % [label, fragment, text])


func _on_quit_requested() -> void:
	_quit_calls += 1


# --- Files and prepared runs -------------------------------------------------------

func _fresh_dir(test_name: String) -> String:
	var path := TEST_ROOT + "/" + test_name
	_remove_tree(path)
	DirAccess.make_dir_recursive_absolute(path)
	return path


func _remove_tree(path: String) -> void:
	if not DirAccess.dir_exists_absolute(path):
		return
	var dir := DirAccess.open(path)
	if dir == null:
		return
	for file in dir.get_files():
		DirAccess.remove_absolute(path + "/" + file)
	for sub in dir.get_directories():
		_remove_tree(path + "/" + sub)
	DirAccess.remove_absolute(path)


func _finals(dir: String) -> int:
	var count := 0
	for file in DirAccess.get_files_at(dir):
		if file.ends_with(".tgsave"):
			count += 1
	return count


## Fixture start (month 1, no projects) with other opening stocks and/or jobs.
func _custom_state(stocks: Dictionary, assignments: Dictionary = {}) -> StateScript:
	var state := StateScript.make_fixture()
	for r in stocks:
		state.stocks[r] = stocks[r]
	for job in assignments:
		state.assignments[job] = assignments[job]
	return state


## Writes state as the initial generation of a fresh directory (real P4 codec).
func _write_initial(dir: String, state: StateScript) -> void:
	var store := StoreScript.new(dir, null, CodecScript.new())
	_check(store.write_generation(state, {}).is_committed(), "custom initial P4 generation written in " + dir)


## Directory whose run has `count` committed projects (0 workers each), commissioned
## one per sealed month through the controller from a well-stocked custom start.
func _dir_with_projects(test_name: String, count: int) -> String:
	var dir := _fresh_dir(test_name)
	_write_initial(dir, _custom_state({"coin": 5000, "food": 5000, "stone": 5000, "wood": 5000}))
	var controller := ControllerScript.new(dir)
	_check(controller.open(), "prepared run opens")
	for i in count:
		var kind := "farm" if i % 2 == 0 else "quarry"
		var ok := controller.commission_project(kind, 0, "normal") and controller.seal(controller.get_seal_token())
		_check(ok, "prepared month %d commissions %s" % [i + 1, kind])
		if not ok:
			break
	_check_eq(controller.get_baseline().projects.size(), count, "prepared run has %d projects" % count)
	return dir


# --- Scene access ------------------------------------------------------------------

func _frames(count: int) -> void:
	for i in count:
		await process_frame


## The scene is untyped (script instance without class_name).
func _mount(dir: String, io: FaultIOScript = null, view_size: Vector2 = BASE, ui_scale: float = 1.0, insets: Variant = Vector4.ZERO):
	var viewport := SubViewport.new()
	viewport.name = "TestViewport"
	viewport.size = Vector2i(view_size)
	root.add_child(viewport)
	var controller := ControllerScript.new(dir, io)
	var ui = MainScene.instantiate()
	ui.setup(controller, _on_quit_requested, ui_scale, insets)
	viewport.add_child(ui)
	await _frames(3)
	return ui


func _unmount(ui) -> void:
	var viewport: Node = ui.get_parent()
	viewport.queue_free()
	await _frames(2)


func _node(ui, node_name: String) -> Node:
	return ui.find_child(node_name, true, false)


func _text(ui, node_name: String) -> String:
	var node := _node(ui, node_name)
	if node == null:
		return ""
	return str(node.get("text"))


func _visible(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	return control != null and control.is_visible_in_tree()


func _disabled(ui, node_name: String) -> bool:
	var node := _node(ui, node_name)
	return node == null or bool(node.get("disabled"))


## Joined texts of the visible rows of a line list (WarningsList, EventsList, ...).
func _lines(ui, list_name: String) -> String:
	return "\n".join(ui.visible_lines(list_name))


func _controller(ui) -> ControllerScript:
	return ui.get_controller()


func _plan(ui) -> Dictionary:
	return _controller(ui).get_plan_values()


func _scroll(ui) -> ScrollContainer:
	return _node(ui, "Scroll") as ScrollContainer


func _max_scroll(ui) -> int:
	var bar := _scroll(ui).get_v_scroll_bar()
	return maxi(0, int(bar.max_value - bar.page))


func _descendants(node: Node) -> Array:
	var out := []
	for child in node.get_children():
		out.append(child)
		out.append_array(_descendants(child))
	return out


## Whole rect inside the viewport (0.5 px tolerance).
func _on_screen(rect: Rect2, view_size: Vector2) -> bool:
	return rect.position.x >= -0.5 and rect.position.y >= -0.5 and rect.end.x <= view_size.x + 0.5 and rect.end.y <= view_size.y + 0.5


## Centre of the part of a control that is visible (inside the scroll area when it
## lives in it).
func _visible_point(ui, control: Control) -> Vector2:
	var rect := control.get_global_rect()
	var scroll := _scroll(ui)
	if scroll.is_ancestor_of(control):
		rect = rect.intersection(scroll.get_global_rect())
	return rect.get_center()


## Visible interactive controls outside the scroll area that are not fully inside
## the viewport (fixed actions must never be off screen).
func _fixed_off_screen(ui, view_size: Vector2) -> PackedStringArray:
	var out := PackedStringArray()
	var scroll := _scroll(ui)
	for node in _descendants(ui):
		if node is Control and (node as Control).has_meta("p3_interactive") and (node as Control).is_visible_in_tree() and not scroll.is_ancestor_of(node):
			if not _on_screen((node as Control).get_global_rect(), view_size):
				out.append(str(node.name))
	return out


# --- Input synthesis -----------------------------------------------------------------

func _push_touch(viewport: SubViewport, point: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = point
	touch.pressed = pressed
	viewport.push_input(touch)


func _push_drag(viewport: SubViewport, point: Vector2, relative: Vector2, velocity: Vector2 = Vector2.ZERO) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = point
	drag.relative = relative
	drag.velocity = velocity
	viewport.push_input(drag)


func _push_motion(viewport: SubViewport, point: Vector2, relative: Vector2, held: bool, emulated: bool) -> void:
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	motion.relative = relative
	motion.button_mask = MOUSE_BUTTON_MASK_LEFT if held else 0
	if emulated:
		motion.device = InputEvent.DEVICE_ID_EMULATION
	viewport.push_input(motion)


func _push_button(viewport: SubViewport, point: Vector2, pressed: bool, emulated: bool) -> void:
	var button := InputEventMouseButton.new()
	button.button_index = MOUSE_BUTTON_LEFT
	button.pressed = pressed
	button.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
	button.position = point
	button.global_position = point
	if emulated:
		button.device = InputEvent.DEVICE_ID_EMULATION
	viewport.push_input(button)


## Finger tap: ScreenTouch down, emulated mouse move+press, ScreenTouch up,
## emulated mouse release.
func _tap(ui, point: Vector2) -> void:
	var viewport: SubViewport = ui.get_parent()
	_push_touch(viewport, point, true)
	_push_motion(viewport, point, Vector2.ZERO, false, true)
	_push_button(viewport, point, true, true)
	_push_touch(viewport, point, false)
	_push_button(viewport, point, false, true)
	await _frames(2)


## Finger swipe: touch + emulated mouse press, ScreenDrag + emulated motion per step
## (velocity is the native finger velocity reported with every drag), release of both.
func _swipe(ui, start: Vector2, step: Vector2, steps: int = 3, velocity: Vector2 = Vector2.ZERO, release: bool = true) -> void:
	var viewport: SubViewport = ui.get_parent()
	_push_touch(viewport, start, true)
	_push_motion(viewport, start, Vector2.ZERO, false, true)
	_push_button(viewport, start, true, true)
	var position := start
	for i in steps:
		position += step
		_push_drag(viewport, position, step, velocity)
		_push_motion(viewport, position, step, true, true)
	if release:
		_push_touch(viewport, position, false)
		_push_button(viewport, position, false, true)
	await _frames(2)


## Taps a control (scrolled into view first when inside the scroll area). Returns
## whether it was enabled; a disabled control is still tapped, which must do nothing.
func _tap_node(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	_check(control != null and control.is_visible_in_tree(), "%s exists and is visible before a tap" % node_name)
	if control == null or not control.is_visible_in_tree():
		return false
	var enabled := not bool(control.get("disabled"))
	var scroll := _scroll(ui)
	if scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
		_check(scroll.get_global_rect().grow(1.0).encloses(control.get_global_rect()), "%s fully visible before tap" % node_name)
	await _tap(ui, _visible_point(ui, control))
	return enabled


## Real desktop mouse click (device 0) on a control: motion, press, release.
func _click_node(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _scroll(ui)
	if scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	var point := _visible_point(ui, control)
	var viewport: SubViewport = ui.get_parent()
	_push_motion(viewport, point, Vector2.ZERO, false, false)
	_push_button(viewport, point, true, false)
	_push_button(viewport, point, false, false)
	await _frames(2)


func _wheel_down(ui, point: Vector2) -> void:
	var viewport: SubViewport = ui.get_parent()
	for pressed in [true, false]:
		var wheel := InputEventMouseButton.new()
		wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
		wheel.pressed = pressed
		wheel.factor = 1.0
		wheel.position = point
		wheel.global_position = point
		viewport.push_input(wheel)
	await _frames(2)


func _key(ui, keycode: int, unicode: int = 0) -> void:
	var viewport: SubViewport = ui.get_parent()
	for pressed in [true, false]:
		var key := InputEventKey.new()
		key.keycode = keycode
		key.physical_keycode = keycode
		key.unicode = unicode
		key.pressed = pressed
		viewport.push_input(key)
	await _frames(2)


## Taps the number field of an allocation row (job id, project id or "new") and types
## a value (text edit + Enter key).
func _type_value(ui, key: String, value: String) -> void:
	await _tap_node(ui, "Field_" + key)
	var edit := _node(ui, "Edit_" + key) as LineEdit
	_check(edit != null and edit.is_visible_in_tree(), "number editor opens after a tap on the field (" + key + ")")
	if edit == null:
		return
	edit.text = value
	edit.caret_column = value.length()
	await _key(ui, KEY_ENTER)


## Taps a control that opens the confirmation dialog, then confirms or keeps planning.
func _tap_and_answer(ui, node_name: String, confirm: bool) -> void:
	await _tap_node(ui, node_name)
	_check(_visible(ui, "ConfirmOverlay"), node_name + " asks for confirmation")
	await _tap_node(ui, "ConfirmOk" if confirm else "ConfirmCancel")
	_check(not _visible(ui, "ConfirmOverlay"), "dialog closed after answering " + node_name)


## Seals on Overview through the Seal button (debounce ended first).
func _seal_via_ui(ui) -> bool:
	ui.end_seal_debounce()
	await _frames(1)
	if ui.current_tab() != 0:
		await _tap_node(ui, "NavOverview")
	var enabled: bool = await _tap_node(ui, "SealButton")
	return enabled
