class_name TouchScrollContainer
extends ScrollContainer
## ScrollContainer with explicit one-finger vertical drag scrolling.
##
## Native InputEventScreenTouch/ScreenDrag events bubble up here from passive
## content (cards, containers and labels use MOUSE_FILTER_PASS/IGNORE). Small
## finger movement below drag_deadzone never scrolls, so taps stay taps. Touch-
## emulated mouse events that reach the container are consumed so the built-in
## touch drag cannot scroll a second time for the same finger. Real mouse input
## (wheel, scrollbar) is left to the built-in behaviour for desktop.
## Interactive controls (buttons, spin boxes) keep STOP and handle their own taps;
## a press that slides off a button is cancelled by Godot's release-action buttons.

## Finger travel in pixels before a touch becomes a scroll.
var drag_deadzone: float = 12.0

var _touch_index: int = -1
var _touch_start: Vector2 = Vector2.ZERO
var _scroll_start: int = 0
var _dragging: bool = false

## Inertia tuning at drag_deadzone 12 (scaled by drag_deadzone / 12).
const BASE_DEADZONE := 12.0
const MIN_FLING_SPEED := 250.0  # px/s needed on release to start a fling
const MAX_FLING_SPEED := 6000.0  # px/s cap
const STOP_SPEED := 30.0  # px/s below which inertia ends
const FRICTION := 3.5  # exponential decay rate per second
const MAX_SAMPLE_AGE_MSEC := 80  # last drag older than this means a paused finger

var _last_velocity_y: float = 0.0
var _last_drag_msec: int = -1
var _inertia_velocity: float = 0.0  # scroll px/s (positive scrolls down)
var _inertia_active: bool = false
var _fraction: float = 0.0
var _expected_scroll: int = 0


func _ready() -> void:
	set_process(false)


func _exit_tree() -> void:
	stop_inertia()


func _notification(what: int) -> void:
	if what == NOTIFICATION_VISIBILITY_CHANGED and not is_visible_in_tree():
		stop_inertia()


## Observes every event in the viewport without consuming it, so a new finger on
## any control (or a real wheel/scrollbar press over this container) halts a fling.
func _input(event: InputEvent) -> void:
	if not _inertia_active:
		return
	if event is InputEventScreenTouch and (event as InputEventScreenTouch).pressed:
		stop_inertia()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var button := event as InputEventMouseButton
		if button.pressed and get_global_rect().has_point(button.global_position):
			stop_inertia()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		stop_inertia()
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			stop_inertia()
			if _touch_index == -1:
				_touch_index = touch.index
				_touch_start = touch.position
				_scroll_start = scroll_vertical
				_dragging = false
				_last_velocity_y = 0.0
				_last_drag_msec = -1
		elif touch.index == _touch_index:
			if _dragging and not touch.canceled:
				_start_inertia()
			_touch_index = -1
			_dragging = false
		accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			var dy := drag.position.y - _touch_start.y
			if not _dragging and absf(dy) >= drag_deadzone:
				_dragging = true
			if _dragging:
				scroll_vertical = _scroll_start - int(round(dy))
				_last_velocity_y = drag.velocity.y
				_last_drag_msec = Time.get_ticks_msec()
		accept_event()
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()


func _process(delta: float) -> void:
	step_inertia(delta)


func is_touch_dragging() -> bool:
	return _dragging


func is_inertia_active() -> bool:
	return _inertia_active


func stop_inertia() -> void:
	_inertia_active = false
	_inertia_velocity = 0.0
	_fraction = 0.0
	set_process(false)


## Advances a fling by delta seconds (called from _process; public for tests).
func step_inertia(delta: float) -> void:
	if not _inertia_active:
		return
	if scroll_vertical != _expected_scroll:
		stop_inertia()  # target was reset or moved externally
		return
	_inertia_velocity *= exp(-FRICTION * delta)
	if absf(_inertia_velocity) < STOP_SPEED * _scale():
		stop_inertia()
		return
	_fraction += _inertia_velocity * delta
	var whole := int(_fraction)
	if whole == 0:
		return
	_fraction -= whole
	var bar := get_v_scroll_bar()
	var max_scroll := maxi(0, int(bar.max_value - bar.page))
	var target := clampi(scroll_vertical + whole, 0, max_scroll)
	scroll_vertical = target
	_expected_scroll = scroll_vertical
	if target == 0 or target == max_scroll:
		stop_inertia()


func _scale() -> float:
	return maxf(drag_deadzone, 1.0) / BASE_DEADZONE


func _start_inertia() -> void:
	if _last_drag_msec < 0 or Time.get_ticks_msec() - _last_drag_msec > MAX_SAMPLE_AGE_MSEC:
		return
	var speed := clampf(-_last_velocity_y, -MAX_FLING_SPEED * _scale(), MAX_FLING_SPEED * _scale())
	if absf(speed) < MIN_FLING_SPEED * _scale():
		return
	_inertia_velocity = speed
	_fraction = 0.0
	_expected_scroll = scroll_vertical
	_inertia_active = true
	set_process(true)
