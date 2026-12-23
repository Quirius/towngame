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
const MAX_RELEASE_AGE_USEC := 130000  # last finger movement older than this means a paused finger
const VELOCITY_WINDOW_USEC := 100000  # recent finger history used for release velocity
const MIN_SPAN_USEC := 12000  # shorter sample span falls back to native velocity
const MAX_SAMPLES := 12

## Optional monotonic clock in microseconds (tests inject a fake one).
var clock: Callable = Callable()

var _samples: Array = []  # Vector2(position.y, time_usec), strictly increasing time
var _last_velocity_y: float = 0.0
var _last_native_speed: float = 0.0
var _last_measured_speed: float = 0.0
var _last_release_age_msec: int = -1
var _last_start: String = "none"
var _last_stop: String = "none"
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
		stop_inertia("real mouse")
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			stop_inertia("new touch")
			if _touch_index == -1:
				_touch_index = touch.index
				_touch_start = touch.position
				_scroll_start = scroll_vertical
				_dragging = false
				_last_velocity_y = 0.0
				_samples.clear()
				_add_sample(touch.position.y)
		elif touch.index == _touch_index:
			if _dragging and not touch.canceled:
				_start_inertia()
			_touch_index = -1
			_dragging = false
		accept_event()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index:
			_add_sample(drag.position.y)
			var dy := drag.position.y - _touch_start.y
			if not _dragging and absf(dy) >= drag_deadzone:
				_dragging = true
			if _dragging:
				scroll_vertical = _scroll_start - int(round(dy))
				_last_velocity_y = drag.velocity.y
		accept_event()
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()


func _process(delta: float) -> void:
	step_inertia(delta)


func is_touch_dragging() -> bool:
	return _dragging


func is_inertia_active() -> bool:
	return _inertia_active


## Read-only one-line diagnostic of the last release (debug display only).
func debug_line() -> String:
	return "fling native %d measured %d px/s, age %s ms, %s, stop: %s" % [
		int(_last_native_speed), int(_last_measured_speed),
		str(_last_release_age_msec) if _last_release_age_msec >= 0 else "-", _last_start, _last_stop]


func stop_inertia(reason: String = "stopped") -> void:
	if _inertia_active:
		_last_stop = reason
	_inertia_active = false
	_inertia_velocity = 0.0
	_fraction = 0.0
	set_process(false)


## Advances a fling by delta seconds (called from _process; public for tests).
func step_inertia(delta: float) -> void:
	if not _inertia_active:
		return
	if scroll_vertical != _expected_scroll:
		stop_inertia("external scroll change")  # target was reset or moved externally
		return
	_inertia_velocity *= exp(-FRICTION * delta)
	if absf(_inertia_velocity) < STOP_SPEED * _scale():
		stop_inertia("settled")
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
		stop_inertia("clamped")


func _scale() -> float:
	return maxf(drag_deadzone, 1.0) / BASE_DEADZONE


func _now_usec() -> int:
	return int(clock.call()) if clock.is_valid() else Time.get_ticks_usec()


## Records a finger position; coalesced (same time) events replace the last
## sample and out-of-order timestamps are ignored.
func _add_sample(y: float) -> void:
	var t := _now_usec()
	if not _samples.is_empty():
		var last: Vector2 = _samples[-1]
		if t < int(last.y):
			return
		if t == int(last.y):
			_samples[-1] = Vector2(y, t)
			return
	_samples.append(Vector2(y, t))
	if _samples.size() > MAX_SAMPLES:
		_samples.pop_front()


## Finger velocity (px/s, screen y) from recent samples, recency weighted by
## real elapsed time; 0 when the usable span is too short.
func _measured_velocity() -> float:
	var end: Vector2 = _samples[-1]
	var weighted := 0.0
	var weights := 0.0
	var span := 0
	for i in range(_samples.size() - 1, 0, -1):
		var a: Vector2 = _samples[i - 1]
		var b: Vector2 = _samples[i]
		if int(end.y) - int(a.y) > VELOCITY_WINDOW_USEC and i < _samples.size() - 1:
			break
		var dt := int(b.y) - int(a.y)
		var w := float(dt) * (1.0 + float(i) / float(_samples.size()))
		weighted += (b.x - a.x) / (dt / 1.0e6) * w
		weights += w
		span += dt
	if span < MIN_SPAN_USEC or weights <= 0.0:
		return 0.0
	return weighted / weights


func _start_inertia() -> void:
	_last_native_speed = -_last_velocity_y
	_last_measured_speed = 0.0
	_last_release_age_msec = -1
	if _samples.is_empty():
		_last_start = "no start: no samples"
		return
	var age := _now_usec() - int((_samples[-1] as Vector2).y)
	_last_release_age_msec = maxi(age, 0) / 1000
	if age > MAX_RELEASE_AGE_USEC:
		_last_start = "no start: paused"
		return
	var span := int((_samples[-1] as Vector2).y) - int((_samples[0] as Vector2).y)
	var speed := -_measured_velocity()
	_last_measured_speed = speed
	if speed == 0.0 and span < MIN_SPAN_USEC:
		speed = -_last_velocity_y  # too little history: native fallback
	speed = clampf(speed, -MAX_FLING_SPEED * _scale(), MAX_FLING_SPEED * _scale())
	if absf(speed) < MIN_FLING_SPEED * _scale():
		_last_start = "no start: slow"
		return
	_last_start = "start"
	_last_stop = "none"
	_inertia_velocity = speed
	_fraction = 0.0
	_expected_scroll = scroll_vertical
	_inertia_active = true
	set_process(true)
