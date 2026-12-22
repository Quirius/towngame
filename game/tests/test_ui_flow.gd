extends SceneTree
## Headless UI flow tests for ui/main.tscn over a real MonthController.
##
##   godot --headless --path . --script res://tests/test_ui_flow.gd
##
## Every scene gets a controller on a throwaway user://p1_ui_tests/ directory
## (setup() before entering the tree), so the real save directory is never
## opened. Buttons are driven through their pressed signals, and a disabled or
## hidden button counts as "cannot be pressed", like for a player. Layout checks
## use Control geometry at 960x720 and 420x820 (scale 1); they cannot prove
## physical usability on a device.
## Exit code 0 when every check passes, 1 otherwise.

const MainScene := preload("res://ui/main.tscn")
const MainUiScript := preload("res://ui/main_ui.gd")
const ControllerScript := preload("res://app/month_controller.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const MonthStateScript := preload("res://domain/month_state.gd")
const PlanScript := preload("res://domain/plan.gd")
const ResolverScript := preload("res://domain/resolver.gd")
const ReplayDiagnosticScript := preload("res://app/replay_diagnostic.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")

const TEST_ROOT := "user://p1_ui_tests"
const DESKTOP := Vector2(960, 720)
const PORTRAIT := Vector2(420, 820)
const FIXTURE_WIDE := 9007199254740993
const GEN1 := "gen_00000000000000000001.tgsave"

var _checks := 0
var _failures := 0
var _quit_calls := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	await _test_start_and_header()
	await _test_navigation_edits_forecast()
	await _test_undo_and_resets()
	await _test_seal_once_and_double_tap()
	await _test_close_warning_and_restart()
	await _test_save_failure_recovery()
	await _test_reconcile_recovery()
	await _test_failed_closed_and_diagnostics()
	await _test_layouts()
	await _test_passive_mouse_filters()
	await _test_touch_and_pointer(PORTRAIT, 1.0)
	await _test_touch_and_pointer(Vector2(1080, 2100), 2.5)
	await _test_desktop_pointer()
	await _test_replay_diagnostic_hidden()
	_remove_tree(TEST_ROOT)
	print("test_ui_flow: %d checks, %d failures" % [_checks, _failures])
	quit(0 if _failures == 0 else 1)


# --- Harness ------------------------------------------------------------------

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


func _on_quit_requested() -> void:
	_quit_calls += 1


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


func _frames(count: int) -> void:
	for i in count:
		await process_frame


## Instantiates the unmodified full-rect main scene with an injected controller
## on dir, inside a SubViewport of exactly view_size (the headless root window
## is too small to host it directly).
func _mount(dir: String, io: FaultIOScript = null, view_size: Vector2 = DESKTOP, ui_scale: float = 1.0):
	var viewport := SubViewport.new()
	viewport.name = "TestViewport"
	viewport.size = Vector2i(view_size)
	root.add_child(viewport)
	var controller := ControllerScript.new(StoreScript.new(dir, io))
	var ui = MainScene.instantiate()
	ui.setup(controller, _on_quit_requested, ui_scale)
	viewport.add_child(ui)
	await _frames(3)
	return ui


func _unmount(ui) -> void:
	var viewport: Node = ui.get_parent()
	viewport.queue_free()
	await _frames(2)


func _node(ui, node_name: String) -> Node:
	return ui.find_child(node_name, true, false)


## Presses a button the way a player could: only when visible and enabled.
func _press(ui, node_name: String) -> bool:
	var button := _node(ui, node_name) as Button
	if button == null or button.disabled or not button.is_visible_in_tree():
		return false
	button.pressed.emit()
	return true


func _text(ui, node_name: String) -> String:
	var label := _node(ui, node_name) as Label
	return label.text if label != null else ""


func _visible(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	return control != null and control.is_visible_in_tree()


func _spin(ui, id: String) -> SpinBox:
	return _node(ui, "Spin_" + id) as SpinBox


func _set_spin(ui, id: String, value: float) -> void:
	_spin(ui, id).value = value


func _controller(ui) -> ControllerScript:
	return ui.get_controller()


func _plan(ui) -> Dictionary:
	return _controller(ui).get_plan_values()


func _pure_month2(choices: Dictionary) -> MonthStateScript:
	var errors: Array[String] = []
	var baseline := MonthStateScript.make_fixture()
	var plan := PlanScript.from_baseline(baseline, errors)
	plan.apply_edits(choices, errors)
	return ResolverScript.resolve(baseline, plan.freeze()).get_state()


## Native touch swipe pushed into the test viewport (no mouse emulation).
func _touch_swipe(ui, start: Vector2, step: Vector2, steps: int = 4) -> void:
	var viewport: SubViewport = ui.get_parent()
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = start
	touch.pressed = true
	viewport.push_input(touch)
	var position := start
	for i in steps:
		position += step
		var drag := InputEventScreenDrag.new()
		drag.index = 0
		drag.position = position
		drag.relative = step
		viewport.push_input(drag)
	var release := InputEventScreenTouch.new()
	release.index = 0
	release.position = position
	release.pressed = false
	viewport.push_input(release)
	await _frames(2)


## Real left-click (motion, press, release) at the control's on-screen centre.
func _click(ui, control: Control) -> void:
	var viewport: SubViewport = ui.get_parent()
	var point := control.get_global_rect().get_center()
	var motion := InputEventMouseMotion.new()
	motion.position = point
	motion.global_position = point
	viewport.push_input(motion)
	for pressed in [true, false]:
		var button := InputEventMouseButton.new()
		button.button_index = MOUSE_BUTTON_LEFT
		button.pressed = pressed
		button.button_mask = MOUSE_BUTTON_MASK_LEFT if pressed else 0
		button.position = point
		button.global_position = point
		viewport.push_input(button)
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


## Centre of the part of control that is visible inside the scroll area.
func _visible_point(ui, control: Control) -> Vector2:
	var area := (_node(ui, "Scroll") as Control).get_global_rect()
	return control.get_global_rect().intersection(area).get_center()


func _on_screen(rect: Rect2, view_size: Vector2) -> bool:
	return rect.position.x >= -0.5 and rect.position.y >= -0.5 and rect.end.x <= view_size.x + 0.5 and rect.end.y <= view_size.y + 0.5


func _descendants(node: Node) -> Array:
	var out := []
	for child in node.get_children():
		out.append(child)
		out.append_array(_descendants(child))
	return out


# --- Tests ----------------------------------------------------------------------

func _test_start_and_header() -> void:
	var dir := _fresh_dir("start")
	var ui = await _mount(dir)
	_check(_text(ui, "HeaderMonth").contains("Month 1"), "header shows month 1")
	_check(_text(ui, "HeaderMonth").contains("Generation 0"), "header shows generation")
	var header := _text(ui, "HeaderValues")
	_check(header.contains("Sample A 10") and header.contains("Sample B -3") and header.contains("Sample C 4"), "header shows committed samples")
	_check(header.contains("Wide counter %d" % FIXTURE_WIDE), "header shows exact wide value")
	_check(_visible(ui, "OverviewPage") and not _visible(ui, "ManagementPage"), "starts on overview")
	_check(_visible(ui, "SealButton") and not (_node(ui, "SealButton") as Button).disabled, "seal available on overview")
	_check(_text(ui, "StatusLabel").contains("Planning month 1"), "status shows planning")
	_check(_text(ui, "OutcomeLabel").contains("No month sealed"), "no outcome yet")
	_check(_text(ui, "PendingLabel").contains("No changes"), "no pending changes")
	_check(not _visible(ui, "RetryButton") and not _visible(ui, "ReconcileButton") and not _visible(ui, "ReopenButton"), "no recovery actions when healthy")
	_check_eq(_finals(dir), 1, "initial generation saved")
	await _unmount(ui)


func _test_navigation_edits_forecast() -> void:
	var dir := _fresh_dir("navigation")
	var ui = await _mount(dir)
	_check(_press(ui, "ManageButton"), "open management")
	_check(_visible(ui, "ManagementPage") and not _visible(ui, "OverviewPage"), "management page shown")
	_check(not _visible(ui, "SealButton") and not _press(ui, "SealButton"), "no Seal outside overview")

	_set_spin(ui, "sample_a", 77)
	_check_eq(_plan(ui)["sample_a"], 77, "exact spin edit applied")
	_check(_text(ui, "Info_sample_a").contains("committed 10, plan 77"), "row shows committed vs plan")
	_check(_press(ui, "Plus_sample_b"), "step sample b up")
	_check(_press(ui, "Minus_sample_c"), "step sample c down")
	_check_eq(_plan(ui), {"sample_a": 77, "sample_b": -2, "sample_c": 3}, "plan after edits")
	var header := _text(ui, "HeaderValues")
	_check(header.contains("Sample A 10") and not header.contains("77"), "header stays committed during planning")

	_set_spin(ui, "sample_a", 500)
	_check_eq(_plan(ui)["sample_a"], 100, "typed value clamped to allowed range")
	_set_spin(ui, "sample_a", 77)

	_check(_press(ui, "BackButton"), "back to overview")
	_check(_visible(ui, "OverviewPage") and _visible(ui, "SealButton"), "overview with seal again")
	var pending := _text(ui, "PendingLabel")
	_check(pending.contains("Sample A: 10 -> 77") and pending.contains("Sample B: -3 -> -2") and pending.contains("Sample C: 4 -> 3"), "net pending changes listed")
	var forecast := _text(ui, "ForecastLabel")
	_check(forecast.contains("Sample A 77") and forecast.contains("Wide counter %d" % (FIXTURE_WIDE + 75)), "known forecast shown")
	_check(not forecast.contains("Roll total"), "uncertain value not in known forecast")
	_check(_text(ui, "UncertainLabel").contains("Roll total"), "uncertain value listed separately")
	_check(not _text(ui, "HeaderValues").contains("77"), "forecast not in header")
	_check_eq(_controller(ui).get_baseline().rng.get_draw_count(), 0, "rendering consumed no RNG")
	_check_eq(_finals(dir), 1, "planning saved nothing")

	_press(ui, "ManageButton")
	_check_eq(_spin(ui, "sample_a").value, 77.0, "navigation keeps provisional values")
	_set_spin(ui, "sample_a", 10)
	_press(ui, "BackButton")
	_check(not _text(ui, "PendingLabel").contains("Sample A"), "reverted edit removed from net pending")
	await _unmount(ui)


func _test_undo_and_resets() -> void:
	var dir := _fresh_dir("undo_resets")
	var ui = await _mount(dir)
	_press(ui, "ManageButton")
	_check((_node(ui, "UndoButton") as Button).disabled, "undo disabled without changes")
	_check((_node(ui, "ResetAllButton") as Button).disabled, "reset all disabled without changes")
	_set_spin(ui, "sample_a", 77)
	_set_spin(ui, "sample_b", 5)
	_set_spin(ui, "sample_c", 9)
	_check(not _press(ui, "Plus_sample_c"), "plus disabled at maximum")
	_check(_press(ui, "UndoButton"), "undo")
	_check_eq(_plan(ui)["sample_c"], 4, "undo reverts last edit")
	_check(_press(ui, "ResetGroup_alpha"), "reset group alpha")
	_check_eq(_plan(ui), {"sample_a": 10, "sample_b": -3, "sample_c": 4}, "group reset restores alpha")
	_check(not _press(ui, "ResetGroup_alpha"), "group reset disabled when group clean")
	_check(_press(ui, "UndoButton"), "undo group reset")
	_check_eq(_plan(ui), {"sample_a": 77, "sample_b": 5, "sample_c": 4}, "undo restores group")
	_set_spin(ui, "sample_c", 0)
	_check(_press(ui, "ResetGroup_beta"), "reset group beta")
	_check_eq(_plan(ui)["sample_c"], 4, "beta reset restores sample c only")
	_check_eq(_plan(ui)["sample_a"], 77, "beta reset leaves alpha")
	_check(_press(ui, "ResetAllButton"), "reset all")
	_check(_controller(ui).pending_changes().is_empty(), "reset all clears pending")
	_check(_text(ui, "StatusLabel").contains("Undo restores"), "reset all explains undo guard")
	_check(_press(ui, "UndoButton"), "undo reset all")
	_check_eq(_plan(ui), {"sample_a": 77, "sample_b": 5, "sample_c": 4}, "reset all undone")
	_check_eq(_finals(dir), 1, "edits and resets saved nothing")
	await _unmount(ui)


func _test_seal_once_and_double_tap() -> void:
	var dir := _fresh_dir("seal")
	var ui = await _mount(dir)
	_press(ui, "ManageButton")
	_set_spin(ui, "sample_a", 20)
	_set_spin(ui, "sample_b", 5)
	_press(ui, "BackButton")
	_check(_press(ui, "SealButton"), "first tap seals")
	_check(not _press(ui, "SealButton"), "second immediate tap blocked")
	_check(ui.is_seal_locked(), "seal debounce active")
	_check(_text(ui, "HeaderMonth").contains("Month 2"), "header advanced exactly once")
	_check_eq(_finals(dir), 2, "exactly one generation saved")
	_check(_controller(ui).get_baseline().equals(_pure_month2({"sample_a": 20, "sample_b": 5, "sample_c": 4})), "sealed state equals single pure resolution")
	_check(_text(ui, "OutcomeLabel").contains("Rolls: 4, 4, 3, 2 (sum 13)"), "outcome shown")
	_check(_text(ui, "HeaderValues").contains("Sample A 20"), "header shows new committed values")
	_check(_text(ui, "PendingLabel").contains("No changes"), "next plan starts clean")
	_check(_text(ui, "StatusLabel").contains("sealed and saved"), "seal confirmation shown")

	ui.end_seal_debounce()
	_check(_press(ui, "SealButton"), "deliberate later tap seals next month")
	_check(_text(ui, "HeaderMonth").contains("Month 3") and _finals(dir) == 3, "second month sealed once")
	await _unmount(ui)

	var reopened = await _mount(dir)
	_check(_text(reopened, "HeaderMonth").contains("Month 3"), "sealed months persist after restart")
	_check(_text(reopened, "OutcomeLabel").contains("Month 2 -> 3"), "persisted outcome shown after restart")
	await _unmount(reopened)


func _test_close_warning_and_restart() -> void:
	var dir := _fresh_dir("close")
	var ui = await _mount(dir)
	_press(ui, "ManageButton")
	_set_spin(ui, "sample_a", 55)
	ui.go_back()
	_check(_visible(ui, "OverviewPage"), "back from management returns to overview")
	var quits := _quit_calls
	ui.request_close()
	_check(_visible(ui, "ConfirmOverlay"), "close with pending changes warns")
	_check(_text(ui, "ConfirmLabel").contains("1 unsealed change"), "warning names unsealed changes")
	_check_eq(_quit_calls, quits, "no quit before confirmation")
	_check(_press(ui, "ConfirmCancel"), "cancel close")
	_check(not _visible(ui, "ConfirmOverlay") and _plan(ui)["sample_a"] == 55, "cancel keeps planning")
	ui.request_close()
	ui.go_back()
	_check(not _visible(ui, "ConfirmOverlay") and _quit_calls == quits, "back dismisses the warning")
	ui.request_close()
	_check(_press(ui, "ConfirmOk"), "confirm discard and close")
	_check_eq(_quit_calls, quits + 1, "quit after confirmation")
	_check_eq(_finals(dir), 1, "closing saved nothing")
	await _unmount(ui)

	var reopened = await _mount(dir)
	_check(_text(reopened, "HeaderMonth").contains("Month 1"), "reopen at committed month")
	_check(_controller(reopened).pending_changes().is_empty(), "reopen discarded unsealed plan")
	_check_eq(_spin(reopened, "sample_a").value, 10.0, "reopen shows committed value")
	var quits_clean := _quit_calls
	reopened.request_close()
	_check(not _visible(reopened, "ConfirmOverlay") and _quit_calls == quits_clean + 1, "close without pending quits directly")
	await _unmount(reopened)


func _test_save_failure_recovery() -> void:
	var dir := _fresh_dir("save_failure")
	var io := FaultIOScript.new()
	var ui = await _mount(dir, io)
	_press(ui, "ManageButton")
	_set_spin(ui, "sample_a", 20)
	_press(ui, "BackButton")
	io.fail_write = true
	_press(ui, "SealButton")
	_check(_text(ui, "HeaderMonth").contains("Month 1"), "failed save keeps month 1 in header")
	_check(_text(ui, "StatusLabel").contains("could not be saved"), "save failure explained")
	_check(_visible(ui, "ErrorLabel") and not _text(ui, "ErrorLabel").is_empty(), "storage error visible")
	_check(_visible(ui, "RetryButton") and _visible(ui, "DiscardButton"), "retry and discard offered")
	_check(not _visible(ui, "ReconcileButton") and not _visible(ui, "ReopenButton"), "no unsafe actions offered")
	_check(not _press(ui, "SealButton"), "seal blocked after failed save")
	_press(ui, "ManageButton")
	_check(not _spin(ui, "sample_a").editable and not _press(ui, "Plus_sample_a"), "plan locked while save failed")
	_check_eq(_spin(ui, "sample_a").value, 20.0, "plan still shown")
	_press(ui, "BackButton")
	ui.request_close()
	_check(_text(ui, "ConfirmLabel").contains("not saved"), "close warns about unsaved sealed month")
	_press(ui, "ConfirmCancel")
	_check(_press(ui, "RetryButton"), "retry while storage still failing")
	_check(_text(ui, "HeaderMonth").contains("Month 1") and _visible(ui, "RetryButton"), "still month 1 with retry after failing retry")
	io.fail_write = false
	_check(_press(ui, "RetryButton"), "retry after storage recovers")
	_check(_text(ui, "HeaderMonth").contains("Month 2"), "retry exposes saved month")
	_check(not _visible(ui, "RetryButton"), "retry hidden after success")
	_check(_controller(ui).get_baseline().equals(_pure_month2({"sample_a": 20, "sample_b": -3, "sample_c": 4})), "retry saved the same resolution")
	await _unmount(ui)

	var dir2 := _fresh_dir("discard")
	var io2 := FaultIOScript.new()
	var ui2 = await _mount(dir2, io2)
	_press(ui2, "ManageButton")
	_set_spin(ui2, "sample_a", 20)
	_press(ui2, "BackButton")
	io2.fail_write = true
	_press(ui2, "SealButton")
	io2.fail_write = false
	_check(_press(ui2, "DiscardButton"), "discard offered")
	_check(_visible(ui2, "ConfirmOverlay"), "discard asks first")
	_check(_press(ui2, "ConfirmOk"), "confirm discard")
	_check(not _visible(ui2, "DiscardButton") and _text(ui2, "HeaderMonth").contains("Month 1"), "back to planning month 1")
	_check_eq(_plan(ui2)["sample_a"], 20, "plan kept after discard")
	_check(_press(ui2, "SealButton"), "seal again after discard")
	_check(_text(ui2, "HeaderMonth").contains("Month 2"), "month 2 after resealing")
	await _unmount(ui2)


func _test_reconcile_recovery() -> void:
	var dir := _fresh_dir("reconcile")
	var io := FaultIOScript.new()
	var ui = await _mount(dir, io)
	io.rename_then_fail = true
	_press(ui, "SealButton")
	_check(_text(ui, "HeaderMonth").contains("Month 1"), "uncertain save does not show next month")
	_check(_visible(ui, "ReconcileButton"), "reconcile offered")
	_check(not _visible(ui, "RetryButton") and not _visible(ui, "DiscardButton"), "retry/discard hidden while uncertain")
	_check(_text(ui, "StatusLabel").contains("not be re-rolled"), "uncertain state explained")
	_check(not _press(ui, "SealButton"), "seal blocked while uncertain")
	_check(_press(ui, "ReconcileButton"), "reconcile while storage unreadable")
	_check(_visible(ui, "ReconcileButton") and _text(ui, "HeaderMonth").contains("Month 1"), "still uncertain")
	io.rename_then_fail = false
	io.fail_reads = false
	_check(_press(ui, "ReconcileButton"), "reconcile after storage recovers")
	_check(_text(ui, "HeaderMonth").contains("Month 2"), "reconciled month shown")
	_check_eq(_finals(dir), 2, "no duplicate generation")
	await _unmount(ui)


func _test_failed_closed_and_diagnostics() -> void:
	var dir := _fresh_dir("failed_closed")
	var file := FileAccess.open(dir + "/notes.txt", FileAccess.WRITE)
	file.store_string("not a generation")
	file.close()
	var ui = await _mount(dir)
	_check(_text(ui, "HeaderMonth").contains("No month loaded"), "no month in header when storage unsafe")
	_check(_text(ui, "StatusLabel").contains("cannot be loaded safely"), "fail-closed explained")
	_check(_text(ui, "ErrorLabel").contains("unrecognised"), "fail-closed error shown")
	_check(_visible(ui, "ReopenButton"), "check storage offered")
	_check(not _press(ui, "SealButton"), "seal unavailable")
	_check_eq(_finals(dir), 0, "no silent new run")
	_check(_press(ui, "ReopenButton"), "check storage again")
	_check_eq(_finals(dir), 0, "still no new run while unknown file remains")
	DirAccess.remove_absolute(dir + "/notes.txt")
	_check(_press(ui, "ReopenButton"), "check storage after cleanup")
	_check(_text(ui, "HeaderMonth").contains("Month 1"), "new run only once storage is truly empty")
	_check(not _visible(ui, "ReopenButton"), "check storage hidden when healthy")
	await _unmount(ui)

	var dir2 := _fresh_dir("corrupt_latest")
	var ui2 = await _mount(dir2)
	_press(ui2, "SealButton")
	await _unmount(ui2)
	var corrupt := FileAccess.open(dir2 + "/" + GEN1, FileAccess.WRITE)
	corrupt.store_string("corrupted")
	corrupt.close()
	var ui3 = await _mount(dir2)
	_check(_text(ui3, "HeaderMonth").contains("Month 1"), "corrupt latest falls back to previous month")
	_check(_visible(ui3, "DiagnosticsLabel") and _text(ui3, "DiagnosticsLabel").contains(GEN1), "recovery diagnostic visible")
	await _unmount(ui3)


func _check_fit(ui, view_size: Vector2, label: String, min_target: float = 48.0) -> void:
	var margin := _node(ui, "Margin") as Control
	_check(margin.get_combined_minimum_size().x <= view_size.x + 0.5, label + ": minimum width fits")
	var clipped: Array[String] = []
	var small: Array[String] = []
	for node in _descendants(ui):
		if not (node is Button or node is SpinBox or node is Label):
			continue
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		var rect := control.get_global_rect()
		if rect.position.x < -0.5 or rect.end.x > view_size.x + 0.5:
			clipped.append(String(control.name))
		if (node is Button or node is SpinBox) and (rect.size.y < min_target or rect.size.x < min_target):
			small.append(String(control.name))
	_check(clipped.is_empty(), label + ": no horizontal clipping %s" % [clipped])
	_check(small.is_empty(), label + ": touch targets at least %d px %s" % [int(min_target), small])


func _test_layouts() -> void:
	for view_size in [DESKTOP, PORTRAIT]:
		var tag := "%dx%d" % [int(view_size.x), int(view_size.y)]
		var dir := _fresh_dir("layout_" + tag)
		var ui = await _mount(dir, null, view_size)
		_check_eq((ui as Control).get_global_rect(), Rect2(Vector2.ZERO, view_size), tag + ": root fills the viewport exactly")
		_check_eq(Vector2((ui.get_parent() as SubViewport).size), view_size, tag + ": viewport size")
		var narrow: bool = view_size.x < 720
		_check_eq(ui.is_narrow_layout(), narrow, tag + ": layout mode")
		_check_eq((_node(ui, "OverviewGrid") as GridContainer).columns, 1 if narrow else 2, tag + ": overview columns")
		_check_fit(ui, view_size, tag + " overview")
		var seal := (_node(ui, "SealButton") as Control).get_global_rect()
		_check(seal.end.y <= view_size.y + 0.5 and seal.position.y >= 0.0, tag + ": seal button on screen without scrolling")
		var header := (_node(ui, "Header") as Control).get_global_rect()
		_check(header.position.y >= 0.0 and header.end.y < seal.position.y, tag + ": header fixed above content")
		var nav := (_node(ui, "NavBar") as Control).get_global_rect()
		var scroll_rect := (_node(ui, "Scroll") as Control).get_global_rect()
		_check(_on_screen(nav, view_size) and nav.position.y >= header.end.y and nav.end.y <= scroll_rect.position.y, tag + ": nav bar fixed between header and scroll area")
		_check(_on_screen((_node(ui, "ManageButton") as Control).get_global_rect(), view_size), tag + ": Manage fully on screen")
		_check(_on_screen((_node(ui, "BackButton") as Control).get_global_rect(), view_size), tag + ": Overview fully on screen")
		_press(ui, "ManageButton")
		await _frames(3)
		_check_fit(ui, view_size, tag + " management")
		_press(ui, "BackButton")
		ui.request_close()
		await _frames(3)
		_check_fit(ui, view_size, tag + " (no dialog when clean)")
		_press(ui, "ManageButton")
		_set_spin(ui, "sample_a", 30)
		ui.request_close()
		await _frames(3)
		var dialog := (_node(ui, "ConfirmDialog") as Control).get_global_rect()
		_check(dialog.position.x >= 0.0 and dialog.end.x <= view_size.x + 0.5, tag + ": close warning fits")
		_check_fit(ui, view_size, tag + " close warning")
		await _unmount(ui)


func _collect_filter_problems(node: Node, problems: Array[String]) -> void:
	for child in node.get_children():
		if not (child is Control):
			continue
		var control := child as Control
		if child is BaseButton or child is Range or child is LineEdit:
			if control.mouse_filter != Control.MOUSE_FILTER_STOP:
				problems.append("%s should STOP" % control.name)
			continue
		var expected := Control.MOUSE_FILTER_IGNORE if child is Label else Control.MOUSE_FILTER_PASS
		if control.mouse_filter != expected:
			problems.append("%s (%s) filter %d" % [control.name, control.get_class(), control.mouse_filter])
		_collect_filter_problems(child, problems)


func _test_passive_mouse_filters() -> void:
	var dir := _fresh_dir("mouse_filters")
	var ui = await _mount(dir, null, PORTRAIT)
	var problems: Array[String] = []
	_collect_filter_problems(_node(ui, "Scroll"), problems)
	_check(problems.is_empty(), "every passive control in the scroll area passes input %s" % [problems])
	_check_eq((_node(ui, "ForecastCard") as Control).mouse_filter, Control.MOUSE_FILTER_PASS, "forecast card no longer stops input")
	_check((_node(ui, "Scroll") as Control).mouse_filter != Control.MOUSE_FILTER_IGNORE, "scroll container receives input")
	_check_eq((_node(ui, "Scroll") as ScrollContainer).scroll_deadzone, 12, "explicit scroll deadzone at scale 1")
	await _unmount(ui)


## Native touch drag over passive content scrolls; real clicks drive the fixed
## navigation, group edits and Seal; swipes never edit or seal.
func _test_touch_and_pointer(view_size: Vector2, ui_scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view_size.x), int(view_size.y), str(ui_scale)]
	var dir := _fresh_dir("touch_%d_%d" % [int(view_size.x), int(ui_scale * 10)])
	var ui = await _mount(dir, null, view_size, ui_scale)
	var scroll := _node(ui, "Scroll") as ScrollContainer
	var seal := _node(ui, "SealButton") as Control
	var manage := _node(ui, "ManageButton") as Control
	var back := _node(ui, "BackButton") as Control
	_check(ui.is_narrow_layout(), tag + ": phone layout")
	_check_eq(scroll.scroll_deadzone, int(12 * ui_scale), tag + ": scroll deadzone scaled")

	# Real clicks on Seal: one month, the immediate second click is ignored.
	await _click(ui, seal)
	await _click(ui, seal)
	_check(_text(ui, "HeaderMonth").contains("Month 2"), tag + ": clicked Seal advanced once")
	_check_eq(_finals(dir), 2, tag + ": double click saved one generation")
	ui.end_seal_debounce()
	await _frames(2)

	# Swipe over the passive forecast card.
	var pages := _node(ui, "Pages") as Control
	_check(pages.size.y > scroll.size.y, tag + ": overview taller than scroll area")
	scroll.scroll_vertical = 0
	await _frames(2)
	var plan_before := _plan(ui)
	await _touch_swipe(ui, _visible_point(ui, _node(ui, "ForecastCard") as Control), Vector2(0, -50 * ui_scale))
	_check(scroll.scroll_vertical > 0, tag + ": touch drag over forecast card scrolls (now %d)" % scroll.scroll_vertical)
	_check_eq(_plan(ui), plan_before, tag + ": swipe made no edit")
	_check_eq(_finals(dir), 2, tag + ": swipe did not seal")
	_check(_text(ui, "HeaderMonth").contains("Month 2"), tag + ": swipe did not advance")
	var scroll_top := scroll.get_global_rect().position.y
	_check(_on_screen(manage.get_global_rect(), view_size) and manage.get_global_rect().end.y <= scroll_top, tag + ": Manage stays reachable while scrolled")
	_check(_on_screen(seal.get_global_rect(), view_size), tag + ": Seal stays reachable while scrolled")

	var settled := scroll.scroll_vertical
	await _touch_swipe(ui, scroll.get_global_rect().get_center(), Vector2(0, -2 * ui_scale), 2)
	_check_eq(scroll.scroll_vertical, settled, tag + ": movement inside deadzone does not scroll")

	# Fixed Manage by real click while the overview is scrolled.
	await _click(ui, manage)
	_check(_visible(ui, "ManagementPage") and not _visible(ui, "OverviewPage"), tag + ": clicked Manage opens management")
	_check(not _visible(ui, "SealButton"), tag + ": no Seal on management")
	_check_eq(scroll.scroll_vertical, 0, tag + ": management starts at top")

	# Swipe over a management group panel (its title area is passive).
	_check(pages.size.y > scroll.size.y, tag + ": management taller than scroll area")
	var group := _node(ui, "Group_alpha") as Control
	var title := (group.get_child(0) as Control).get_child(0) as Control
	await _touch_swipe(ui, _visible_point(ui, title), Vector2(0, -50 * ui_scale))
	_check(scroll.scroll_vertical > 0, tag + ": touch drag over group panel scrolls")
	_check_eq(_plan(ui), plan_before, tag + ": management swipe made no edit")

	# Real clicks on group edits, each scrolled into view first.
	for edit in [["Plus_sample_c", "sample_c", 1], ["Minus_sample_a", "sample_a", -1], ["Plus_sample_b", "sample_b", 1]]:
		var button := _node(ui, edit[0]) as Control
		scroll.ensure_control_visible(button)
		await _frames(2)
		var rect := button.get_global_rect()
		_check(scroll.get_global_rect().encloses(rect), tag + ": %s visible before tap" % edit[0])
		var before: int = _plan(ui)[edit[1]]
		await _click(ui, button)
		_check_eq(_plan(ui)[edit[1]], before + edit[2], tag + ": tap on %s edits once" % edit[0])

	# Fixed Overview button reachable at the bottom of the page.
	scroll.scroll_vertical = 100000
	await _frames(2)
	_check(_on_screen(back.get_global_rect(), view_size) and back.get_global_rect().end.y <= scroll.get_global_rect().position.y, tag + ": Overview reachable while scrolled")
	await _click(ui, back)
	_check(_visible(ui, "OverviewPage") and _visible(ui, "SealButton"), tag + ": clicked Overview returns with Seal")
	_check(_text(ui, "PendingLabel").contains("Sample C"), tag + ": tapped edits shown as pending")
	_check_fit(ui, view_size, tag + " after interaction", 48.0 * ui_scale)

	await _click(ui, seal)
	await _click(ui, seal)
	_check(_text(ui, "HeaderMonth").contains("Month 3"), tag + ": second sealed month by click")
	_check_eq(_finals(dir), 3, tag + ": cooldown still blocks the double click")
	await _unmount(ui)


func _test_desktop_pointer() -> void:
	var dir := _fresh_dir("desktop_pointer")
	var ui = await _mount(dir, null, DESKTOP)
	await _click(ui, _node(ui, "ManageButton") as Control)
	_check(_visible(ui, "ManagementPage"), "desktop click opens management")
	await _click(ui, _node(ui, "Plus_sample_b") as Control)
	_check_eq(_plan(ui)["sample_b"], -2, "desktop click edits")
	await _click(ui, _node(ui, "BackButton") as Control)
	_check(_visible(ui, "OverviewPage"), "desktop click returns to overview")
	await _unmount(ui)

	# Mouse wheel over passive content in a narrow desktop window.
	var dir2 := _fresh_dir("desktop_wheel")
	var ui2 = await _mount(dir2, null, PORTRAIT)
	var scroll := _node(ui2, "Scroll") as ScrollContainer
	_check((_node(ui2, "Pages") as Control).size.y > scroll.size.y, "narrow window overview needs scrolling")
	await _wheel_down(ui2, _visible_point(ui2, _node(ui2, "ForecastCard") as Control))
	_check(scroll.scroll_vertical > 0, "mouse wheel over a card scrolls")
	_check_eq(_finals(dir2), 1, "wheel did not seal")
	await _unmount(ui2)


func _test_replay_diagnostic_hidden() -> void:
	var result := ReplayDiagnosticScript.run()
	_check(result["ok"], "replay diagnostic passes")
	_check_eq(result["sha256"], ReplayDiagnosticScript.PINNED_SHA256, "replay diagnostic digest")
	_check_eq(MainUiScript.format_self_check(result), "Debug replay self-check: MATCH (178d7ed9)", "self-check line format")
	var failed := result.duplicate()
	failed["ok"] = false
	failed["sha256"] = "0123456789abcdef"
	_check_eq(MainUiScript.format_self_check(failed),
		"Debug replay self-check: FAIL (01234567, expected 178d7ed9)", "failed self-check line format")
	var dir := _fresh_dir("no_dev_controls")
	var ui = await _mount(dir)
	_check(not _text(ui, "StatusLabel").contains("self-check"), "no self-check line outside Android debug builds")
	var exposed: Array[String] = []
	for node in _descendants(ui):
		if node is Button:
			var caption := (node as Button).text.to_lower()
			var text := caption + " " + String(node.name).to_lower()
			if text.contains("diagnostic") or text.contains("replay") or text.contains("debug") or caption.begins_with("save"):
				exposed.append(String(node.name))
	_check(exposed.is_empty(), "no developer or manual-save controls %s" % [exposed])
	await _unmount(ui)
