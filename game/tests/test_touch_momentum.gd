extends SceneTree
## Focused tests for inertial touch scrolling in ui/touch_scroll_container.gd.
##
##   godot --headless --path . --script res://tests/test_touch_momentum.gd
##
## Native InputEventScreenTouch / InputEventScreenDrag (nonzero velocity) are
## pushed into a SubViewport; inertia is then advanced with step_inertia() at a
## fixed delta so results are deterministic. Not Android hardware verification.
## Exit code 0 when every check passes, 1 otherwise.

const ContainerScript := preload("res://ui/touch_scroll_container.gd")

var _checks := 0
var _failures := 0


func _initialize() -> void:
	_run.call_deferred()


func _check(ok: bool, label: String) -> void:
	_checks += 1
	if not ok:
		_failures += 1
		printerr("FAIL: ", label)


func _run() -> void:
	for config in [[Vector2(420, 820), 12.0], [Vector2(1080, 2100), 30.0]]:
		await _run_size(config[0], config[1])
	print("test_touch_momentum: %d checks, %d failures" % [_checks, _failures])
	quit(1 if _failures > 0 else 0)


func _make(size: Vector2, deadzone: float) -> Array:
	var viewport := SubViewport.new()
	viewport.size = Vector2i(size)
	viewport.gui_disable_input = false
	root.add_child(viewport)
	var scroll: TouchScrollContainer = ContainerScript.new()
	scroll.drag_deadzone = deadzone
	scroll.size = size
	viewport.add_child(scroll)
	var content := VBoxContainer.new()
	content.custom_minimum_size = Vector2(size.x, size.y * 20.0)
	var button := Button.new()
	button.text = "tap"
	button.custom_minimum_size = Vector2(size.x, size.y * 0.1)
	content.add_child(button)
	var filler := Control.new()
	filler.custom_minimum_size = Vector2(size.x, size.y * 20.0)
	filler.mouse_filter = Control.MOUSE_FILTER_PASS
	content.add_child(filler)
	scroll.add_child(content)
	await process_frame
	await process_frame
	return [viewport, scroll]


func _touch(viewport: SubViewport, y: float, pressed: bool, canceled: bool = false) -> void:
	var e := InputEventScreenTouch.new()
	e.index = 0
	e.position = Vector2(50, y)
	e.pressed = pressed
	e.canceled = canceled
	viewport.push_input(e)


func _drag(viewport: SubViewport, y: float, rel: float, vel: float) -> void:
	var e := InputEventScreenDrag.new()
	e.index = 0
	e.position = Vector2(50, y)
	e.relative = Vector2(0, rel)
	e.velocity = Vector2(0, vel)
	viewport.push_input(e)


## Swipes up by 100 px*k with the given release velocity; returns scroll at release.
func _swipe(viewport: SubViewport, scroll: TouchScrollContainer, k: float, vel: float, release: bool = true) -> int:
	_touch(viewport, 400.0, true)
	_drag(viewport, 400.0 - 50.0 * k, -50.0 * k, vel)
	_drag(viewport, 400.0 - 100.0 * k, -50.0 * k, vel)
	var at_release := scroll.scroll_vertical
	if release:
		_touch(viewport, 400.0 - 100.0 * k, false)
	return at_release


func _advance(scroll: TouchScrollContainer, seconds: float) -> void:
	var steps := int(seconds * 60.0)
	for i in steps:
		scroll.step_inertia(1.0 / 60.0)


func _run_size(size: Vector2, deadzone: float) -> void:
	var k := deadzone / 12.0
	var tag := " @%dx%d" % [int(size.x), int(size.y)]
	var made := await _make(size, deadzone)
	var viewport: SubViewport = made[0]
	var scroll: TouchScrollContainer = made[1]

	# Fling: finger moves up (negative velocity) -> content continues down.
	var start := _swipe(viewport, scroll, k, -2000.0 * k)
	_check(start > 0 and scroll.is_inertia_active(), "fling starts" + tag)
	_advance(scroll, 0.25)
	var p1 := scroll.scroll_vertical
	_advance(scroll, 0.25)
	var p2 := scroll.scroll_vertical
	_advance(scroll, 0.25)
	var p3 := scroll.scroll_vertical
	_check(p1 > start and p2 > p1 and p3 >= p2, "continues in swipe direction" + tag)
	_check(p2 - p1 > p3 - p2, "decelerates" + tag)
	_advance(scroll, 6.0)
	var settled := scroll.scroll_vertical
	_check(not scroll.is_inertia_active(), "settles and stops" + tag)
	_advance(scroll, 1.0)
	_check(scroll.scroll_vertical == settled, "no motion after stop" + tag)

	# Opposite direction clamps at top with no overscroll. Start the
	# gesture below the interactive button at both viewport sizes.
	scroll.scroll_vertical = int(130.0 * k)
	var y := size.y * 0.35
	_touch(viewport, y, true)
	_drag(viewport, y + 50.0 * k, 50.0 * k, 5000.0 * k)
	_drag(viewport, y + 100.0 * k, 50.0 * k, 5000.0 * k)
	_touch(viewport, y + 100.0 * k, false)
	_check(scroll.scroll_vertical > 0 and scroll.is_inertia_active(), "upward fling starts near top" + tag)
	_advance(scroll, 3.0)
	_check(scroll.scroll_vertical == 0 and not scroll.is_inertia_active(), "clamps at top" + tag)

	# Downward fling near the bottom stops exactly at the limit.
	var bar := scroll.get_v_scroll_bar()
	var max_scroll := int(bar.max_value - bar.page)
	scroll.scroll_vertical = max_scroll - int(130.0 * k)
	_swipe(viewport, scroll, k, -5000.0 * k)
	_check(scroll.scroll_vertical < max_scroll and scroll.is_inertia_active(), "downward fling starts near bottom" + tag)
	_advance(scroll, 3.0)
	_check(scroll.scroll_vertical == max_scroll and not scroll.is_inertia_active(), "clamps at bottom" + tag)

	# Paused finger: stale velocity must not fling.
	scroll.scroll_vertical = 0
	_swipe(viewport, scroll, k, -2000.0 * k, false)
	await create_timer(0.2).timeout
	_touch(viewport, 400.0 - 100.0 * k, false)
	_check(not scroll.is_inertia_active(), "paused release no fling" + tag)

	# Canceled touch, zero velocity, and below-deadzone move: no fling.
	scroll.scroll_vertical = 0
	_touch(viewport, 400.0, true)
	_drag(viewport, 300.0, -100.0, -3000.0)
	_touch(viewport, 300.0, false, true)
	_check(not scroll.is_inertia_active(), "canceled touch no fling" + tag)
	_swipe(viewport, scroll, k, 0.0)
	_check(not scroll.is_inertia_active(), "zero velocity no fling" + tag)
	scroll.scroll_vertical = 0
	_touch(viewport, 400.0, true)
	_drag(viewport, 400.0 - deadzone * 0.5, -deadzone * 0.5, -3000.0)
	_touch(viewport, 400.0, false)
	_check(scroll.scroll_vertical == 0 and not scroll.is_inertia_active(), "deadzone unaffected" + tag)

	# New touch on an interactive control (not consumed) stops inertia.
	scroll.scroll_vertical = 0
	_swipe(viewport, scroll, k, -2000.0 * k)
	_check(scroll.is_inertia_active(), "fling for tap-cancel" + tag)
	_touch(viewport, 5.0, true)
	_check(not scroll.is_inertia_active(), "touch cancels inertia" + tag)
	_touch(viewport, 5.0, false)

	# External reset, real wheel, hide each stop inertia.
	scroll.scroll_vertical = 0
	_swipe(viewport, scroll, k, -2000.0 * k)
	scroll.scroll_vertical = 0
	scroll.step_inertia(1.0 / 60.0)
	_check(not scroll.is_inertia_active(), "external reset stops" + tag)
	scroll.scroll_vertical = 0
	_swipe(viewport, scroll, k, -2000.0 * k)
	var wheel := InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.pressed = true
	wheel.position = Vector2(50, 400)
	wheel.global_position = wheel.position
	viewport.push_input(wheel)
	_check(not scroll.is_inertia_active(), "real wheel stops" + tag)
	scroll.scroll_vertical = 0
	_swipe(viewport, scroll, k, -2000.0 * k)
	scroll.visible = false
	_check(not scroll.is_inertia_active(), "hide stops" + tag)

	scroll.visible = true
	await process_frame
	await process_frame
	_run_measured(viewport, scroll, size, k, tag)

	viewport.queue_free()
	await process_frame


var _t: int = 1000000  # fake monotonic clock, usec


## Timed finger gesture with native velocity 0: n drags of dy px every step_ms,
## then release after release_ms. Returns scroll at release.
func _timed(viewport: SubViewport, scroll: TouchScrollContainer, y0: float, dy: float, step_ms: float, n: int, release_ms: float) -> int:
	_touch(viewport, y0, true)
	var y := y0
	for i in n:
		_t += int(step_ms * 1000.0)
		y += dy
		_drag(viewport, y, dy, 0.0)
	var at_release := scroll.scroll_vertical
	_t += int(release_ms * 1000.0)
	_touch(viewport, y, false)
	return at_release


func _run_measured(viewport: SubViewport, scroll: TouchScrollContainer, size: Vector2, k: float, tag: String) -> void:
	scroll.clock = func() -> int: return _t
	var y0 := size.y * 0.7
	scroll.scroll_vertical = 0
	var at := _timed(viewport, scroll, y0, -40.0 * k, 16.0, 6, 5.0)
	_check(at > 0 and scroll.is_inertia_active(), "timed positions fling with native velocity 0" + tag)
	_check(scroll.debug_line().contains("start") and scroll.debug_line().contains("native 0"), "debug line reports start" + tag)
	scroll.step_inertia(1.0 / 60.0)
	var a := scroll.scroll_vertical
	_advance(scroll, 0.3)
	_check(a > at and scroll.scroll_vertical > a, "measured fling moves in swipe direction" + tag)
	scroll.stop_inertia()

	# Two display frames (~33 ms) between last move and release keeps momentum.
	scroll.scroll_vertical = 0
	_timed(viewport, scroll, y0, -40.0 * k, 16.0, 6, 33.0)
	_check(scroll.is_inertia_active(), "short release delay keeps momentum" + tag)
	scroll.stop_inertia()

	# Paused past 130 ms: no fling, reason reported.
	scroll.scroll_vertical = 0
	var paused_at := _timed(viewport, scroll, y0, -40.0 * k, 16.0, 6, 200.0)
	_check(paused_at > 0 and scroll.scroll_vertical == paused_at and not scroll.is_inertia_active(), "paused release keeps displacement, no fling" + tag)
	_check(scroll.debug_line().contains("paused"), "debug line reports paused" + tag)

	# Slow swipe: displacement only.
	scroll.scroll_vertical = 0
	var slow_at := _timed(viewport, scroll, y0, -4.0 * k, 100.0, 8, 10.0)
	_check(slow_at > 0 and not scroll.is_inertia_active(), "slow swipe no fling" + tag)

	# Tap / below deadzone with timed events and no native velocity.
	scroll.scroll_vertical = 0
	_timed(viewport, scroll, y0, -2.0 * k, 16.0, 3, 5.0)
	_check(scroll.scroll_vertical == 0 and not scroll.is_inertia_active(), "tap does not fling" + tag)

	# No elapsed time and native 0 never invents velocity; equal timestamps coalesce.
	scroll.scroll_vertical = 0
	_timed(viewport, scroll, y0, -40.0 * k, 0.0, 6, 0.0)
	_check(not scroll.is_inertia_active(), "no elapsed time no fling" + tag)

	# Out-of-order timestamp is ignored and does not corrupt velocity.
	scroll.scroll_vertical = 0
	_touch(viewport, y0, true)
	for i in 4:
		_t += 16000
		_drag(viewport, y0 - 40.0 * k * (i + 1), -40.0 * k, 0.0)
	_t -= 500000
	_drag(viewport, y0 - 160.0 * k, 0.0, 0.0)
	_t += 500000 + 5000
	_touch(viewport, y0 - 160.0 * k, false)
	_check(scroll.is_inertia_active(), "out-of-order sample ignored" + tag)
	scroll.stop_inertia()

	# Release clamp at the top and cancellation by external reset.
	scroll.scroll_vertical = int(130.0 * k)
	_timed(viewport, scroll, y0, 40.0 * k, 16.0, 6, 5.0)
	_check(scroll.is_inertia_active(), "downward finger fling near top" + tag)
	_advance(scroll, 3.0)
	_check(scroll.scroll_vertical == 0 and not scroll.is_inertia_active(), "measured fling clamps at top" + tag)
	scroll.scroll_vertical = 0
	_timed(viewport, scroll, y0, -40.0 * k, 16.0, 6, 5.0)
	scroll.scroll_vertical = 0
	scroll.step_inertia(1.0 / 60.0)
	_check(not scroll.is_inertia_active() and scroll.debug_line().contains("external"), "external reset cancels measured fling" + tag)
	scroll.clock = Callable()
