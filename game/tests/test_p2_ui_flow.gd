extends SceneTree
## Headless UI flow tests for ui/p2_main.tscn over a real P2MonthController.
##
##   godot --headless --path . --script res://tests/test_p2_ui_flow.gd
##
## Scoped to the P2 UI (core rules, persistence and P1 have their own suites).
## Every scene gets a controller on a throwaway user://p2_ui_tests/ directory
## (setup() before entering the tree); neither the P1 nor the P2 active save
## directory is ever opened.
##
## Input fidelity. Everything is pushed into a SubViewport with push_input():
##  * Taps and swipes are real InputEventScreenTouch / InputEventScreenDrag events
##    PAIRED with the InputEventMouseButton / InputEventMouseMotion events that
##    Android emulates from touch (device = InputEvent.DEVICE_ID_EMULATION).
##    push_input() on a viewport does not run the engine's own touch->mouse
##    emulation (that lives in the Input singleton for the OS window), so the
##    emulated half is synthesised by this script, in the order Godot emits it
##    (touch, then emulated mouse). Buttons react only to the emulated mouse
##    half, so every tap must edit exactly once (no duplicate edits).
##  * Desktop checks use real (device 0) mouse clicks and wheel events.
##  * Nothing calls pressed.emit() or sets values directly.
## This is NOT hardware Android verification and does not exercise a real
## touchscreen, IME or the Android OS; no Android emulator or device was used.
## Layout checks use Control geometry at 420x820 (scale 1), 1080x2100 (scale
## 2.5) and 960x720 (desktop).
## Exit code 0 when every check passes, 1 otherwise.

const MainScene := preload("res://ui/p2_main.tscn")
const MainUiScript := preload("res://ui/p2_main_ui.gd")
const ControllerScript := preload("res://app/p2_month_controller.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const ReplayDiagnosticScript := preload("res://app/p2_replay_diagnostic.gd")
const FaultIOScript := preload("res://tests/fault_storage_io.gd")

const TEST_ROOT := "user://p2_ui_tests"
const DESKTOP := Vector2(960, 720)
const PORTRAIT := Vector2(420, 820)
const HIGH_DPI := Vector2(1080, 2100)
const HIGH_DPI_SCALE := 2.5
const PINNED := "ef4ea62c4020e96169c9d3dd4bb633672ff05202b1b00e1a1e7e4dc0eacabe5b"
const RESOURCES: Array[String] = ["food", "wood", "stone", "coin"]

var _checks := 0
var _failures := 0
var _quit_calls := 0


func _initialize() -> void:
	_run.call_deferred()


func _run() -> void:
	_test_project_settings()
	await _test_start_overview()
	await _test_tap_flow(PORTRAIT, 1.0)
	await _test_tap_flow(HIGH_DPI, HIGH_DPI_SCALE)
	await _test_swipes(PORTRAIT, 1.0)
	await _test_swipes(HIGH_DPI, HIGH_DPI_SCALE)
	await _test_passive_mouse_filters()
	await _test_layout(DESKTOP, 1.0)
	await _test_layout(PORTRAIT, 1.0)
	await _test_layout(HIGH_DPI, HIGH_DPI_SCALE)
	await _test_desktop_pointer()
	await _test_save_failure()
	await _test_reconcile()
	await _test_failed_closed()
	await _test_replay_status()
	_remove_tree(TEST_ROOT)
	print("test_p2_ui_flow: %d checks, %d failures" % [_checks, _failures])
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


## The scene is untyped (script instance without class_name), like in the P1 suite.
func _mount(dir: String, io: FaultIOScript = null, view_size: Vector2 = DESKTOP, ui_scale: float = 1.0, self_check: bool = false):
	var viewport := SubViewport.new()
	viewport.name = "TestViewport"
	viewport.size = Vector2i(view_size)
	root.add_child(viewport)
	var controller := ControllerScript.new(dir, io)
	var ui = MainScene.instantiate()
	ui.setup(controller, _on_quit_requested, ui_scale, self_check)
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
	var label := _node(ui, node_name) as Label
	return label.text if label != null else ""


func _visible(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	return control != null and control.is_visible_in_tree()


func _controller(ui) -> ControllerScript:
	return ui.get_controller()


func _plan(ui) -> Dictionary:
	return _controller(ui).get_plan_values()


func _scroll(ui) -> ScrollContainer:
	return _node(ui, "Scroll") as ScrollContainer


func _descendants(node: Node) -> Array:
	var out := []
	for child in node.get_children():
		out.append(child)
		out.append_array(_descendants(child))
	return out


func _on_screen(rect: Rect2, view_size: Vector2) -> bool:
	return rect.position.x >= -0.5 and rect.position.y >= -0.5 and rect.end.x <= view_size.x + 0.5 and rect.end.y <= view_size.y + 0.5


## Centre of the part of control that is visible inside the scroll area.
func _visible_point(ui, control: Control) -> Vector2:
	var area := _scroll(ui).get_global_rect()
	return control.get_global_rect().intersection(area).get_center()


# --- Input synthesis ------------------------------------------------------------

func _push_touch(viewport: SubViewport, point: Vector2, pressed: bool) -> void:
	var touch := InputEventScreenTouch.new()
	touch.index = 0
	touch.position = point
	touch.pressed = pressed
	viewport.push_input(touch)


func _push_drag(viewport: SubViewport, point: Vector2, relative: Vector2) -> void:
	var drag := InputEventScreenDrag.new()
	drag.index = 0
	drag.position = point
	drag.relative = relative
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


## Finger swipe: touch + emulated mouse press, ScreenDrag + emulated motion per
## step, release of both.
func _swipe(ui, start: Vector2, step: Vector2, steps: int = 3) -> void:
	var viewport: SubViewport = ui.get_parent()
	_push_touch(viewport, start, true)
	_push_motion(viewport, start, Vector2.ZERO, false, true)
	_push_button(viewport, start, true, true)
	var position := start
	for i in steps:
		position += step
		_push_drag(viewport, position, step)
		_push_motion(viewport, position, step, true, true)
	_push_touch(viewport, position, false)
	_push_button(viewport, position, false, true)
	await _frames(2)


## Taps a visible control (scrolling it into view first when it is inside the
## scroll area). Returns whether it was enabled; a disabled control is still
## tapped, which must do nothing.
func _tap_node(ui, node_name: String) -> bool:
	var control := _node(ui, node_name) as Control
	if control == null or not control.is_visible_in_tree():
		return false
	var enabled := not (control is BaseButton and (control as BaseButton).disabled)
	var scroll := _scroll(ui)
	if scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
		_check(scroll.get_global_rect().grow(1.0).encloses(control.get_global_rect()), "%s fully visible before tap" % node_name)
	await _tap(ui, control.get_global_rect().get_center())
	return enabled


## Real desktop mouse click (device 0) on a control, scrolled into view first:
## motion, press, release.
func _click_node(ui, node_name: String) -> void:
	var control := _node(ui, node_name) as Control
	var scroll := _scroll(ui)
	if scroll.is_ancestor_of(control):
		scroll.ensure_control_visible(control)
		await _frames(2)
	var point := control.get_global_rect().get_center()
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


# --- Tests ----------------------------------------------------------------------

func _test_project_settings() -> void:
	# P14 is the default scene. This suite still mounts P2.
	_check_eq(ProjectSettings.get_setting("application/run/main_scene"), "res://ui/p14_main.tscn", "main scene is P14")
	_check(ResourceLoader.exists("res://ui/p12_main.tscn"), "P12 scene retained")
	_check(ResourceLoader.exists("res://ui/p11_main.tscn"), "P11 scene retained")
	_check(ResourceLoader.exists("res://ui/p3_main.tscn"), "P3 scene retained")
	_check(ResourceLoader.exists("res://ui/p2_main.tscn"), "P2 scene retained")
	_check_eq(ProjectSettings.get_setting("application/config/name"), "TownGame", "app name unchanged")
	_check(str(ProjectSettings.get_setting("application/config/description")).contains("TownGame P14 Production and Market upgrades"), "description names the current P14 production packet")
	_check(ResourceLoader.exists("res://ui/main.tscn"), "P1 scene retained")
	_check_eq(ControllerScript.DEFAULT_DIRECTORY, "user://towngame/p2_active_run", "P2 data path")
	_check_eq(StoreScript.DEFAULT_DIRECTORY, "user://towngame/active_run", "P1 data path untouched")
	var presets := FileAccess.get_file_as_string("res://export_presets.cfg")
	_check(presets.contains("package/unique_name=\"com.towngame.game\""), "package name unchanged")


func _test_start_overview() -> void:
	var dir := _fresh_dir("start")
	var ui = await _mount(dir, null, PORTRAIT)
	_check(_text(ui, "HeaderMonth").contains("Committed month 1") and _text(ui, "HeaderMonth").contains("Generation 0"), "header shows committed month")
	var header := _text(ui, "HeaderValues")
	_check(header.contains("Food 60") and header.contains("Wood 30") and header.contains("Stone 24") and header.contains("Coin 40"), "header shows committed stock")
	var committed := _text(ui, "CommittedLabel")
	_check(committed.contains("Food 60") and committed.contains("Wood 30") and committed.contains("Stone 24") and committed.contains("Coin 40"), "overview shows committed stock")
	_check(committed.contains("Households 12") and committed.contains("Housing capacity 8 units (4 households unhoused)"), "overview shows households and housing capacity")
	var food := _text(ui, "Ledger_food")
	_check(food.contains("Opening 60") and food.contains("Net flow +5") and food.contains("ordinary household activity already included"), "food forecast opening and net flow")
	_check(food.contains("Applied routine +5") and food.contains("Household top-up -4") and food.contains("Competing claims 0") and food.contains("Closing 61"), "food forecast applied, top-up, claims, closing")
	_check(_text(ui, "Ledger_wood").contains("Housing materials -4") and _text(ui, "Ledger_wood").contains("Closing 27"), "wood forecast housing materials")
	_check(_text(ui, "Ledger_stone").contains("Closing 24") and _text(ui, "Ledger_coin").contains("Closing 43"), "stone and coin forecast closing")
	var housing := _text(ui, "ForecastHousingLabel")
	_check(housing.contains("capacity 8 -> 9") and housing.contains("Built 1 of 2 desired") and housing.contains("labor needed 6, used 3, available 4"), "housing capacity gain and labor quantified")
	_check(housing.contains("Wood 4 of 8") and housing.contains("Limited by: labor"), "housing materials and limiting factor")
	_check(housing.contains("Food need: 4 food required from the stockpile, 4 supplied, 0 unmet"), "household need quantified")
	_check(_text(ui, "ShortagesLabel").contains("limited by labor"), "housing shortage listed")
	_check(_text(ui, "ForecastNote").contains("nothing is debited"), "forecast labelled as not debited")
	_check(_text(ui, "OutcomeLabel").contains("No month sealed"), "no sealed outcome yet")
	_check(_text(ui, "PendingLabel").contains("No changes"), "no pending changes")
	_check(_text(ui, "StatusLabel").contains("Planning month 1") and not _text(ui, "StatusLabel").contains("self-check"), "status without self-check line")
	_check(not _visible(ui, "RetryButton") and not _visible(ui, "ReconcileButton") and not _visible(ui, "ReopenButton"), "no recovery actions when healthy")
	_check(_visible(ui, "OverviewPage") and not _visible(ui, "ManagementPage") and _visible(ui, "SealButton"), "starts on Overview with Seal")
	_check_eq(_finals(dir), 1, "initial generation saved, nothing else")
	await _unmount(ui)


## Full flow with real touch+emulated-mouse taps at one display size.
func _test_tap_flow(view_size: Vector2, ui_scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view_size.x), int(view_size.y), str(ui_scale)]
	var dir := _fresh_dir("flow_%d" % int(view_size.x))
	var ui = await _mount(dir, null, view_size, ui_scale)
	_check(ui.is_narrow_layout(), tag + ": phone layout")

	await _tap_node(ui, "ManageButton")
	_check(_visible(ui, "ManagementPage") and not _visible(ui, "OverviewPage"), tag + ": tap on Manage opens it")
	_check(not _visible(ui, "SealButton"), tag + ": no Seal on Manage")
	_check_eq(_plan(ui)["claim_a_reserve"], false, tag + ": default protection initially")
	_check(_text(ui, "ProtectionLabel").contains("Default protection is in force"), tag + ": default protection stated")

	await _tap_node(ui, "Res_claim_a_food")
	await _tap_node(ui, "Prio_claim_a_high")
	for i in 6:
		await _tap_node(ui, "Plus10_claim_a")
	for i in 3:
		await _tap_node(ui, "Plus1_claim_a")
	_check_eq(_plan(ui)["claim_a_resource"], "food", tag + ": tap set resource")
	_check_eq(_plan(ui)["claim_a_priority"], "high", tag + ": tap set priority")
	_check_eq(_plan(ui)["claim_a_amount"], 63, tag + ": nine taps edited the amount exactly nine steps")
	_check_eq(_text(ui, "Amount_claim_a"), "63", tag + ": amount shown")
	_check(_text(ui, "ClaimInfo_claim_a").contains("Committed: Wood 0, normal priority.") and _text(ui, "ClaimInfo_claim_a").contains("Plan: Food 63, high priority"), tag + ": committed vs plan shown")
	_check_eq(_plan(ui)["claim_a_reserve"], false, tag + ": editing a claim does not enable the override")
	_check(not _text(ui, "HeaderValues").contains("63"), tag + ": header stays committed while planning")

	await _tap_node(ui, "BackButton")
	_check(_visible(ui, "OverviewPage") and _visible(ui, "SealButton"), tag + ": tap on Overview returns with Seal")
	_check(_text(ui, "ForecastClaimsLabel").contains("Claim A (Food, high priority, default order): requested 63, paid 61, short 2"), tag + ": default protection: claim short quantified")
	_check(_text(ui, "ForecastHousingLabel").contains("4 supplied, 0 unmet"), tag + ": default protection: households fully supplied")
	_check(_text(ui, "Ledger_food").contains("Competing claims -61") and _text(ui, "Ledger_food").contains("Closing 0"), tag + ": claim debits food forecast")

	await _tap_node(ui, "ManageButton")
	await _tap_node(ui, "Reserve_claim_a_on")
	_check_eq(_plan(ui)["claim_a_reserve"], true, tag + ": explicit reserve override set by tap")
	_check(_text(ui, "ReserveNote_claim_a").contains("OVERRIDE ON") and _text(ui, "ProtectionLabel").contains("OVERRIDE ACTIVE"), tag + ": override clearly flagged")
	var effect := _text(ui, "EffectLabel")
	_check(effect.contains("households lack 2 of 4 food") and effect.contains("2 reserved for other use"), tag + ": override consequence quantified")
	_check(not effect.contains("claim_a:"), tag + ": claim fully supplied under override")
	await _tap_node(ui, "RestoreProtectionButton")
	_check_eq(_plan(ui)["claim_a_reserve"], false, tag + ": Restore default protection clears override")
	_check(_text(ui, "EffectLabel").contains("claim_a: 2 of 63 food not supplied") and not _text(ui, "EffectLabel").contains("households lack"), tag + ": restored protection shifts shortage to the claim")
	_check_eq(_plan(ui)["claim_a_amount"], 63, tag + ": restore keeps claim settings")
	var restore_enabled: bool = await _tap_node(ui, "RestoreProtectionButton")
	_check(not restore_enabled, tag + ": Restore disabled when nothing to restore")
	await _tap_node(ui, "UndoButton")
	_check_eq(_plan(ui)["claim_a_reserve"], true, tag + ": Undo brings the override back (reversible)")

	await _tap_node(ui, "BackButton")
	var pending := _text(ui, "PendingLabel")
	_check(pending.contains("Claim A amount: 0 -> 63") and pending.contains("Claim A reserve override (this month only): off -> ON"), tag + ": net pending changes listed")
	_check(_text(ui, "OutcomeLabel").contains("No month sealed"), tag + ": no sealed outcome before Seal")
	var forecast_closing: Dictionary = _controller(ui).get_forecast().get_closing_stocks()
	_check_eq(forecast_closing["food"], 0, tag + ": forecast closing food")
	for r in RESOURCES:
		_check(_text(ui, "Ledger_" + r).contains("Closing %d" % forecast_closing[r]), tag + ": displayed forecast closing " + r)
	_check_eq(_finals(dir), 1, tag + ": planning saved nothing")

	var token := _controller(ui).get_seal_token()
	await _tap_node(ui, "SealButton")
	var second_seal_enabled: bool = await _tap_node(ui, "SealButton")
	_check(not second_seal_enabled, tag + ": second tap lands on a disabled Seal")
	_check(_text(ui, "HeaderMonth").contains("Committed month 2"), tag + ": sealed exactly one month")
	_check_eq(_finals(dir), 2, tag + ": exactly one generation saved")
	var baseline = _controller(ui).get_baseline()
	var outcome := _controller(ui).get_last_outcome()
	for r in RESOURCES:
		_check_eq(baseline.stocks[r], forecast_closing[r], tag + ": committed stock equals forecast closing " + r)
		_check_eq(outcome["allocation"]["ledger"][r]["closing"], forecast_closing[r], tag + ": saved outcome closing equals forecast " + r)
	var sealed := _text(ui, "OutcomeLabel")
	_check(sealed.contains("SEALED month 1 -> 2") and sealed.contains("Food: opening 60") and sealed.contains("closing 0"), tag + ": sealed outcome shown")
	_check(_text(ui, "HeaderValues").contains("Food 0"), tag + ": header shows new committed stock")
	_check(_text(ui, "ForecastNote").contains("month 2 -> 3") and _text(ui, "Ledger_food").contains("Opening 0"), tag + ": next forecast distinct from sealed outcome")
	_check(not _text(ui, "Ledger_food").contains("SEALED") and not sealed.contains("Forecast"), tag + ": forecast and outcome not mixed")
	_check(not _controller(ui).seal(token), tag + ": stale token cannot seal again")
	_check_eq(_finals(dir), 2, tag + ": stale seal saved nothing")
	_check_eq(_plan(ui)["claim_a_amount"], 63, tag + ": claim amount carried over")
	_check_eq(_plan(ui)["claim_a_resource"], "food", tag + ": claim resource carried over")
	_check_eq(_plan(ui)["claim_a_priority"], "high", tag + ": claim priority carried over")
	_check_eq(_plan(ui)["claim_a_reserve"], false, tag + ": override reset after Seal")
	_check(not _controller(ui).has_override(), tag + ": no override in the next month")
	_check(_text(ui, "PendingLabel").contains("No changes"), tag + ": next plan starts clean")
	_check(_text(ui, "StatusLabel").contains("override was reset"), tag + ": override reset announced")
	await _tap_node(ui, "ManageButton")
	_check(_text(ui, "ReserveNote_claim_a").contains("Default:") and _text(ui, "ClaimInfo_claim_a").contains("Committed: Food 63, high priority"), tag + ": Manage shows carried claim and default protection")
	await _unmount(ui)

	var reopened = await _mount(dir, null, view_size, ui_scale)
	_check(_text(reopened, "HeaderMonth").contains("Committed month 2"), tag + ": cold reopen at sealed month")
	_check_eq(_plan(reopened)["claim_a_amount"], 63, tag + ": claim persists after cold reopen")
	_check_eq(_plan(reopened)["claim_a_reserve"], false, tag + ": no override after cold reopen")
	_check(_text(reopened, "OutcomeLabel").contains("SEALED month 1 -> 2"), tag + ": saved outcome shown after cold reopen")
	_check_eq(_finals(dir), 2, tag + ": reopen saved nothing")
	await _unmount(reopened)


## Swipes over passive content scroll without editing; swipes that start on a
## button neither edit nor seal.
func _test_swipes(view_size: Vector2, ui_scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view_size.x), int(view_size.y), str(ui_scale)]
	var dir := _fresh_dir("swipe_%d" % int(view_size.x))
	var ui = await _mount(dir, null, view_size, ui_scale)
	var scroll := _scroll(ui)
	var travel := int(round(120.0 * ui_scale))
	var step := Vector2(0, -40.0 * ui_scale)
	_check_eq(scroll.scroll_deadzone, int(12 * ui_scale), tag + ": scroll deadzone scaled")
	_check((_node(ui, "Pages") as Control).size.y > scroll.size.y + travel, tag + ": overview taller than scroll area")

	var plan_before := _plan(ui)
	await _swipe(ui, _visible_point(ui, _node(ui, "CommittedCard") as Control), step)
	_check_eq(scroll.scroll_vertical, travel, tag + ": touch drag over a passive card scrolls exactly once")
	_check_eq(_plan(ui), plan_before, tag + ": swipe made no edit")
	_check_eq(_finals(dir), 1, tag + ": swipe did not seal")
	var nav_top := (_node(ui, "NavBar") as Control).get_global_rect()
	_check(_on_screen(nav_top, view_size) and nav_top.end.y <= scroll.get_global_rect().position.y, tag + ": nav stays pinned while scrolled")
	_check(_on_screen((_node(ui, "SealButton") as Control).get_global_rect(), view_size), tag + ": Seal stays reachable while scrolled")

	scroll.scroll_vertical = 0
	await _frames(2)
	await _swipe(ui, _visible_point(ui, _node(ui, "CommittedCard") as Control), Vector2(0, -2.0 * ui_scale), 2)
	_check_eq(scroll.scroll_vertical, 0, tag + ": movement inside the deadzone does not scroll")

	# Timed finger path (native velocity 0) through the real P2 input path flings.
	var touch_scroll := scroll as TouchScrollContainer
	var fake_t := [1000000]
	touch_scroll.clock = func() -> int: return fake_t[0]
	scroll.scroll_vertical = 0
	var timed_viewport: SubViewport = ui.get_parent()
	var finger := _visible_point(ui, _node(ui, "CommittedCard") as Control)
	_push_touch(timed_viewport, finger, true)
	for i in 5:
		fake_t[0] += 16000
		finger += step * 0.5
		_push_drag(timed_viewport, finger, step * 0.5)
	fake_t[0] += 5000
	_push_touch(timed_viewport, finger, false)
	_check(touch_scroll.is_inertia_active(), tag + ": timed finger release starts a fling")
	touch_scroll.stop_inertia()
	touch_scroll.clock = Callable()

	scroll.scroll_vertical = 0
	await _frames(2)
	var seal := _node(ui, "SealButton") as Control
	await _swipe(ui, seal.get_global_rect().get_center(), step)
	_check(_text(ui, "HeaderMonth").contains("Committed month 1") and _finals(dir) == 1, tag + ": swipe starting on Seal does not seal")

	await _tap_node(ui, "ManageButton")
	_check((_node(ui, "Pages") as Control).size.y > scroll.size.y + travel, tag + ": Manage taller than scroll area")
	await _swipe(ui, _visible_point(ui, _node(ui, "ClaimInfo_claim_a") as Control), step)
	_check_eq(scroll.scroll_vertical, travel, tag + ": drag over a claim card's passive area scrolls")
	_check_eq(_plan(ui), plan_before, tag + ": claim card swipe made no edit")

	for button_name in ["Plus10_claim_a", "Res_claim_a_coin", "Reserve_claim_a_on", "Prio_claim_b_high"]:
		var button := _node(ui, button_name) as Control
		scroll.ensure_control_visible(button)
		await _frames(2)
		await _swipe(ui, button.get_global_rect().get_center(), step)
		_check_eq(_plan(ui), plan_before, tag + ": swipe starting on %s made no edit" % button_name)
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
	_collect_filter_problems(_scroll(ui), problems)
	_check(problems.is_empty(), "every passive control in the scroll area passes input %s" % [problems])
	_check_eq((_node(ui, "ForecastCard_food") as Control).mouse_filter, Control.MOUSE_FILTER_PASS, "forecast card passes input")
	_check_eq((_node(ui, "ClaimCard_claim_a") as Control).mouse_filter, Control.MOUSE_FILTER_PASS, "claim card passes input")
	_check_eq((_node(ui, "Reserve_claim_a_on") as Control).mouse_filter, Control.MOUSE_FILTER_STOP, "reserve control takes its own taps")
	await _unmount(ui)


func _check_fit(ui, view_size: Vector2, label: String, min_target: float) -> void:
	var margin := _node(ui, "Margin") as Control
	_check(margin.get_combined_minimum_size().x <= view_size.x + 0.5, label + ": minimum width fits")
	var clipped: Array[String] = []
	var small: Array[String] = []
	for node in _descendants(ui):
		if not (node is Button or node is Label):
			continue
		var control := node as Control
		if not control.is_visible_in_tree():
			continue
		var rect := control.get_global_rect()
		if rect.position.x < -0.5 or rect.end.x > view_size.x + 0.5:
			clipped.append(String(control.name))
		if node is Button and (rect.size.y < min_target or rect.size.x < min_target):
			small.append(String(control.name))
	_check(clipped.is_empty(), label + ": no horizontal clipping %s" % [clipped])
	_check(small.is_empty(), label + ": touch targets at least %d px %s" % [int(min_target), small])


func _test_layout(view_size: Vector2, ui_scale: float) -> void:
	var tag := "%dx%d@%s" % [int(view_size.x), int(view_size.y), str(ui_scale)]
	var dir := _fresh_dir("layout_%d" % int(view_size.x))
	var ui = await _mount(dir, null, view_size, ui_scale)
	var min_target := 44.0 * ui_scale
	_check_eq((ui as Control).get_global_rect(), Rect2(Vector2.ZERO, view_size), tag + ": root fills the viewport")
	_check_eq(ui.is_narrow_layout(), view_size.x / ui_scale < 720.0, tag + ": layout mode")
	_check_eq((_node(ui, "ForecastGrid") as GridContainer).columns, 1 if ui.is_narrow_layout() else 2, tag + ": forecast columns")
	_check_fit(ui, view_size, tag + " overview", min_target)
	var header := (_node(ui, "Header") as Control).get_global_rect()
	var nav := (_node(ui, "NavBar") as Control).get_global_rect()
	var area := _scroll(ui).get_global_rect()
	var seal := (_node(ui, "SealButton") as Control).get_global_rect()
	_check(header.position.y >= 0.0 and header.end.y <= nav.position.y + 0.5, tag + ": header above nav")
	_check(nav.end.y <= area.position.y + 0.5 and _on_screen(nav, view_size), tag + ": nav fixed above the scroll area")
	_check(area.end.y <= seal.position.y + 0.5 and _on_screen(seal, view_size), tag + ": Seal fixed below the scroll area, on screen")
	_check(_on_screen((_node(ui, "ManageButton") as Control).get_global_rect(), view_size) and _on_screen((_node(ui, "BackButton") as Control).get_global_rect(), view_size), tag + ": both nav buttons on screen")
	await _tap_node(ui, "ManageButton")
	_check_fit(ui, view_size, tag + " manage", min_target)
	_check(not _visible(ui, "SealButton"), tag + ": Seal is overview-only")
	await _tap_node(ui, "Plus1_claim_a")
	ui.request_close()
	await _frames(3)
	var dialog := (_node(ui, "ConfirmDialog") as Control).get_global_rect()
	_check(dialog.position.x >= 0.0 and dialog.end.x <= view_size.x + 0.5, tag + ": close warning fits")
	_check_fit(ui, view_size, tag + " close warning", min_target)
	await _unmount(ui)


func _test_desktop_pointer() -> void:
	var dir := _fresh_dir("desktop_pointer")
	var ui = await _mount(dir, null, DESKTOP)
	await _click_node(ui, "ManageButton")
	_check(_visible(ui, "ManagementPage"), "desktop click opens Manage")
	await _click_node(ui, "Plus1_claim_b")
	_check_eq(_plan(ui)["claim_b_amount"], 1, "desktop click edits once")
	await _click_node(ui, "Reserve_claim_b_on")
	_check_eq(_plan(ui)["claim_b_reserve"], true, "desktop click sets the override")
	await _click_node(ui, "RestoreProtectionButton")
	_check_eq(_plan(ui)["claim_b_reserve"], false, "desktop click restores default protection")
	await _click_node(ui, "BackButton")
	_check(_visible(ui, "OverviewPage"), "desktop click returns to Overview")
	await _click_node(ui, "SealButton")
	_check(_text(ui, "HeaderMonth").contains("Committed month 2"), "desktop click seals")
	await _unmount(ui)

	var dir2 := _fresh_dir("desktop_wheel")
	var ui2 = await _mount(dir2, null, PORTRAIT)
	var scroll := _scroll(ui2)
	_check((_node(ui2, "Pages") as Control).size.y > scroll.size.y, "narrow window overview needs scrolling")
	await _wheel_down(ui2, _visible_point(ui2, _node(ui2, "CommittedCard") as Control))
	_check(scroll.scroll_vertical > 0, "mouse wheel over a card scrolls")
	_check_eq(_finals(dir2), 1, "wheel did not seal")
	await _unmount(ui2)


func _test_save_failure() -> void:
	var dir := _fresh_dir("save_failure")
	var io := FaultIOScript.new()
	var ui = await _mount(dir, io, PORTRAIT)
	await _tap_node(ui, "ManageButton")
	await _tap_node(ui, "Plus1_claim_a")
	await _tap_node(ui, "BackButton")
	io.fail_write = true
	await _tap_node(ui, "SealButton")
	_check(_text(ui, "HeaderMonth").contains("Committed month 1"), "failed save keeps month 1 committed")
	_check(_text(ui, "StatusLabel").contains("could not be saved"), "save failure explained")
	_check(_visible(ui, "ErrorLabel") and not _text(ui, "ErrorLabel").is_empty(), "storage error visible")
	_check(_visible(ui, "RetryButton") and _visible(ui, "DiscardButton"), "retry and discard offered")
	_check(not _visible(ui, "ReconcileButton") and not _visible(ui, "ReopenButton"), "no unsafe actions offered")
	var seal_enabled: bool = await _tap_node(ui, "SealButton")
	_check(not seal_enabled, "Seal disabled after a failed save (no double seal)")
	_check_eq(_finals(dir), 1, "failed save wrote no generation")
	await _tap_node(ui, "ManageButton")
	_check(_visible(ui, "LockedLabel"), "Manage says editing is locked")
	var plus_enabled: bool = await _tap_node(ui, "Plus1_claim_a")
	_check(not plus_enabled, "claim edit disabled while save failed")
	_check_eq(_plan(ui)["claim_a_amount"], 1, "plan kept while locked")
	await _tap_node(ui, "BackButton")
	ui.request_close()
	_check(_text(ui, "ConfirmLabel").contains("not saved"), "close warns about the unsaved sealed month")
	await _tap_node(ui, "ConfirmCancel")
	_check(not _visible(ui, "ConfirmOverlay"), "close warning dismissed")
	await _tap_node(ui, "RetryButton")
	_check(_text(ui, "HeaderMonth").contains("Committed month 1") and _visible(ui, "RetryButton"), "retry while storage still fails keeps retry visible")
	io.fail_write = false
	await _tap_node(ui, "RetryButton")
	_check(_text(ui, "HeaderMonth").contains("Committed month 2"), "retry exposes the saved month")
	_check(not _visible(ui, "RetryButton") and not _visible(ui, "ErrorLabel"), "recovery controls and error hidden after success")
	_check_eq(_controller(ui).get_baseline().claims["claim_a"]["amount"], 1, "retry saved the planned claim")
	_check_eq(_finals(dir), 2, "exactly one generation after retry")
	await _unmount(ui)

	var cold = await _mount(dir, null, PORTRAIT)
	_check(_text(cold, "HeaderMonth").contains("Committed month 2"), "cold reopen after retry shows month 2")
	await _unmount(cold)

	var dir2 := _fresh_dir("discard")
	var io2 := FaultIOScript.new()
	var ui2 = await _mount(dir2, io2, PORTRAIT)
	await _tap_node(ui2, "ManageButton")
	await _tap_node(ui2, "Plus10_claim_a")
	await _tap_node(ui2, "BackButton")
	io2.fail_write = true
	await _tap_node(ui2, "SealButton")
	io2.fail_write = false
	await _tap_node(ui2, "DiscardButton")
	_check(_visible(ui2, "ConfirmOverlay"), "discard asks first")
	await _tap_node(ui2, "ConfirmOk")
	_check(not _visible(ui2, "DiscardButton") and _text(ui2, "HeaderMonth").contains("Committed month 1"), "back to planning month 1")
	_check_eq(_plan(ui2)["claim_a_amount"], 10, "plan kept after discard")
	await _tap_node(ui2, "SealButton")
	_check(_text(ui2, "HeaderMonth").contains("Committed month 2"), "month 2 after resealing")
	await _unmount(ui2)


func _test_reconcile() -> void:
	var dir := _fresh_dir("reconcile")
	var io := FaultIOScript.new()
	var ui = await _mount(dir, io, PORTRAIT)
	io.rename_then_fail = true
	await _tap_node(ui, "SealButton")
	_check(_text(ui, "HeaderMonth").contains("Committed month 1"), "uncertain save does not show the next month")
	_check(_visible(ui, "ReconcileButton"), "reconcile offered")
	_check(not _visible(ui, "RetryButton") and not _visible(ui, "DiscardButton"), "retry/discard hidden while uncertain")
	_check(_text(ui, "StatusLabel").contains("resolved twice"), "uncertain state explained")
	var uncertain_seal: bool = await _tap_node(ui, "SealButton")
	_check(not uncertain_seal, "Seal disabled while uncertain")
	await _tap_node(ui, "ReconcileButton")
	_check(_visible(ui, "ReconcileButton") and _text(ui, "HeaderMonth").contains("Committed month 1"), "still uncertain while storage is unreadable")
	io.rename_then_fail = false
	io.fail_reads = false
	await _tap_node(ui, "ReconcileButton")
	_check(_text(ui, "HeaderMonth").contains("Committed month 2"), "reconciled month shown")
	_check_eq(_finals(dir), 2, "no duplicate generation")
	await _unmount(ui)


func _test_failed_closed() -> void:
	var dir := _fresh_dir("failed_closed")
	var file := FileAccess.open(dir + "/notes.txt", FileAccess.WRITE)
	file.store_string("not a generation")
	file.close()
	var ui = await _mount(dir, null, PORTRAIT)
	_check(_text(ui, "HeaderMonth").contains("No month loaded"), "no month in header when storage is unsafe")
	_check(_text(ui, "StatusLabel").contains("cannot be loaded safely"), "fail-closed explained")
	_check(_visible(ui, "ErrorLabel") and not _text(ui, "ErrorLabel").is_empty(), "fail-closed error visible")
	_check(_visible(ui, "ReopenButton"), "check storage offered")
	var closed_seal: bool = await _tap_node(ui, "SealButton")
	_check(not closed_seal, "Seal unavailable")
	_check_eq(_finals(dir), 0, "no silent new run")
	await _tap_node(ui, "ReopenButton")
	_check_eq(_finals(dir), 0, "still no new run while the unknown file remains")
	DirAccess.remove_absolute(dir + "/notes.txt")
	await _tap_node(ui, "ReopenButton")
	_check(_text(ui, "HeaderMonth").contains("Committed month 1"), "run created only once storage is truly empty")
	_check(not _visible(ui, "ReopenButton"), "check storage hidden when healthy")
	await _unmount(ui)


func _test_replay_status() -> void:
	var result := ReplayDiagnosticScript.run()
	_check(result["ok"], "P2 replay diagnostic passes")
	_check_eq(result["sha256"], PINNED, "P2 replay digest")
	_check_eq(ReplayDiagnosticScript.PINNED_SHA256, PINNED, "P2 pin")
	_check_eq(MainUiScript.format_self_check(result), "P2 replay self-check: MATCH (ef4ea62c)", "replay status line")
	var failed := result.duplicate()
	failed["ok"] = false
	failed["sha256"] = "0123456789abcdef"
	_check_eq(MainUiScript.format_self_check(failed), "P2 replay self-check: FAIL (01234567, expected ef4ea62c)", "failed replay status line")
	var printed := JSON.stringify(MainUiScript.diagnostic_summary(result))
	_check(printed.contains(PINNED) and printed.contains("p2_resources"), "diagnostic output prints the P2 digest")
	_check_eq(MainUiScript.COMMAND_ARG, "--towngame-replay-diagnostic", "diagnostic command line argument")

	var dir := _fresh_dir("replay_status")
	var ui = await _mount(dir, null, PORTRAIT, 1.0, true)
	_check(_text(ui, "StatusLabel").contains("MATCH (ef4ea62c)"), "Overview status shows P2 MATCH (ef4ea62c)")
	_check_eq(_finals(dir), 1, "replay status read-only (only the initial generation)")
	var exposed: Array[String] = []
	for node in _descendants(ui):
		if node is Button:
			var text := ((node as Button).text + " " + String(node.name)).to_lower()
			if text.contains("diagnostic") or text.contains("replay") or text.contains("debug") or text.begins_with("save"):
				exposed.append(String(node.name))
	_check(exposed.is_empty(), "no developer or manual-save controls %s" % [exposed])
	await _unmount(ui)
