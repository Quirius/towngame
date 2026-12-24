extends Control
## Capacity bar + horizontal slider for one job allocation.
##
## The track spans the job's capacity (places). Three zones:
##   filled (job colour)        workers assigned now (value)
##   open (light)               places that can still be filled right now
##   hatched (dark)             places that cannot be filled now (the adults
##                              left over after the other jobs are the hard limit)
## The value can never go above hard_cap: dragging stops at the hatched zone, and
## nothing is moved from another job automatically.
##
## Gestures (touch events only; emulated mouse events are ignored):
##   horizontal drag   previewed(value) while moving, committed(value) once on release
##   tap               committed(value at the tap position) once on release
##   vertical drag     decided after `deadzone` canvas pixels: the bar ignores the
##                     whole gesture and the page scrolls (events keep bubbling)
##   finger that only stopped a fling is ignored
## Horizontal drag events are accepted so the page cannot scroll sideways-diagonally
## under a slider drag; touch press/release are never accepted (the scroll container
## must see them to reset). Real mouse: press/drag/release (left button).
## Keyboard (focused): Left/Right +-1, PageUp/PageDown +-5, Home/End.

signal previewed(value: int)
signal committed(value: int)

const ThemeScript := preload("res://ui/p3_theme.gd")

var value: int = 0
var capacity: int = 0
var hard_cap: int = 0
var fill_color: Color = ThemeScript.ACCENT
var disabled: bool = false:
	set(v):
		disabled = v
		queue_redraw()
var ui_scale: float = 1.0
var deadzone: float = 12.0

var _touch_index: int = -1
var _touch_start: Vector2 = Vector2.ZERO
var _origin: int = 0
var _lock: String = ""  # "", "h" (slider drag), "v" (page scroll)
var _armed: bool = false
var _mouse_down: bool = false
var _active: bool = false


func _init() -> void:
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_meta("p3_interactive", true)


func is_dragging() -> bool:
	return _active


## "" (idle / tap pending), "h" or "v"; for tests and the debug page.
func gesture_lock() -> String:
	return _lock


## Sets the displayed state unless a gesture is in progress.
func set_state(new_value: int, new_capacity: int, new_hard_cap: int) -> void:
	if _active:
		return
	if value != new_value or capacity != new_capacity or hard_cap != new_hard_cap:
		value = new_value
		capacity = new_capacity
		hard_cap = new_hard_cap
		queue_redraw()


func _pad() -> float:
	return 14.0 * ui_scale


func x_of(v: int) -> float:
	if capacity <= 0:
		return _pad()
	return _pad() + (size.x - 2.0 * _pad()) * float(v) / float(capacity)


func value_at(local_x: float) -> int:
	if capacity <= 0:
		return 0
	var width := maxf(size.x - 2.0 * _pad(), 1.0)
	return clampi(int(round((local_x - _pad()) / width * capacity)), 0, hard_cap)


func _canvas_position(local: Vector2) -> Vector2:
	return get_global_transform_with_canvas() * local


func _halted_scroller() -> bool:
	var node := get_parent()
	while node != null:
		if "halted_by_touch" in node:
			return bool(node.get("halted_by_touch"))
		node = node.get_parent()
	return false


func _preview(v: int) -> void:
	if v != value:
		value = v
		previewed.emit(v)
		queue_redraw()


func _finish(commit: bool) -> void:
	var changed := value != _origin
	_active = false
	_lock = ""
	_touch_index = -1
	_mouse_down = false
	if commit and changed:
		committed.emit(value)
	elif changed:
		value = _origin
		previewed.emit(value)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		_key(event as InputEventKey)
		return
	if disabled or capacity <= 0:
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _touch_index == -1:
				_touch_index = touch.index
				_touch_start = _canvas_position(touch.position)
				_origin = value
				_lock = ""
				_armed = not _halted_scroller()
				_active = _armed
		elif touch.index == _touch_index:
			if not _active:
				_touch_index = -1
				_lock = ""
			elif touch.canceled:
				_finish(false)
			elif _lock == "h":
				_finish(true)
			elif _lock == "":  # tap: set the value under the finger
				var target := value_at(touch.position.x)
				_touch_index = -1
				_active = false
				if target != value:
					value = target
					queue_redraw()
					committed.emit(value)
			else:  # "v": the page scrolled, nothing is edited
				_finish(false)
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index != _touch_index or not _active:
			return
		if _lock == "":
			var travel := _canvas_position(drag.position) - _touch_start
			if absf(travel.x) >= deadzone and absf(travel.x) > absf(travel.y):
				_lock = "h"
			elif absf(travel.y) >= deadzone:
				_lock = "v"
		if _lock == "h":
			_preview(value_at(drag.position.x))
			accept_event()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return
		accept_event()
		if button.pressed:
			_mouse_down = true
			_active = true
			_origin = value
			_lock = "h"
			_preview(value_at(button.position.x))
		elif _mouse_down:
			_finish(true)
	elif event is InputEventMouseMotion and event.device != InputEvent.DEVICE_ID_EMULATION:
		if _mouse_down:
			_preview(value_at((event as InputEventMouseMotion).position.x))
			accept_event()


func _key(event: InputEventKey) -> void:
	if not has_focus() or disabled or capacity <= 0 or not event.pressed:
		return
	var target := value
	match event.keycode:
		KEY_LEFT:
			target = value - 1
		KEY_RIGHT:
			target = value + 1
		KEY_PAGEDOWN:
			target = value - 5
		KEY_PAGEUP:
			target = value + 5
		KEY_HOME:
			target = 0
		KEY_END:
			target = hard_cap
		_:
			return
	accept_event()
	target = clampi(target, 0, hard_cap)
	if target != value:
		value = target
		queue_redraw()
		committed.emit(value)


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT:
		queue_redraw()


func _draw() -> void:
	var bar_h := minf(size.y * 0.5, 24.0 * ui_scale)
	var top := (size.y - bar_h) * 0.5
	var left := _pad()
	var right := size.x - _pad()
	var track := Rect2(left, top, right - left, bar_h)
	draw_rect(track, ThemeScript.BACKGROUND)
	if capacity > 0:
		var cap_x := x_of(hard_cap)
		var value_x := x_of(value)
		if cap_x > left:
			draw_rect(Rect2(left, top, cap_x - left, bar_h), Color(ThemeScript.STONE, 0.35))
		if value_x > left:
			draw_rect(Rect2(left, top, value_x - left, bar_h), Color(fill_color, 0.4 if disabled else 1.0))
		if cap_x < right:
			_hatch(Rect2(cap_x, top, right - cap_x, bar_h))
			draw_line(Vector2(cap_x, top - 4.0 * ui_scale), Vector2(cap_x, top + bar_h + 4.0 * ui_scale), ThemeScript.TEXT, maxf(2.0, 2.0 * ui_scale))
		var thumb := Vector2(value_x, size.y * 0.5)
		var radius := minf(size.y * 0.5 - 2.0, 13.0 * ui_scale)
		draw_circle(thumb, radius, ThemeScript.TEXT if not disabled else Color(ThemeScript.MUTED, 0.6))
		draw_arc(thumb, radius, 0.0, TAU, 24, ThemeScript.BACKGROUND, maxf(2.0, 2.0 * ui_scale), true)
	draw_rect(track, ThemeScript.PANEL_BORDER, false, maxf(1.0, ui_scale))
	if has_focus():
		draw_style_box(ThemeScript.focus_box(ui_scale), Rect2(Vector2.ZERO, size))


## Diagonal hatching for the places that cannot be filled now.
func _hatch(area: Rect2) -> void:
	draw_rect(area, Color("141210"))
	var slant := area.size.y
	var step := maxf(8.0 * ui_scale, 6.0)
	var sx := area.position.x - slant
	var color := Color(ThemeScript.STONE, 0.55)
	while sx < area.end.x:
		var t0 := maxf(0.0, (area.position.x - sx) / slant)
		var t1 := minf(1.0, (area.end.x - sx) / slant)
		if t0 < t1:
			draw_line(Vector2(sx + t0 * slant, area.end.y - t0 * slant), Vector2(sx + t1 * slant, area.end.y - t1 * slant), color, maxf(1.0, ui_scale))
		sx += step
