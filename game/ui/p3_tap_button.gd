extends Control
## Touch-safe button drawn by hand (no Button node), so a vertical swipe that
## starts on it still scrolls the page and never activates it.
##
## Touch: the button watches InputEventScreenTouch / ScreenDrag and NEVER
## accepts them, so they keep bubbling to the TouchScrollContainer (MOUSE_FILTER_PASS).
## A finger that travels farther than `deadzone` (canvas pixels, so it still counts
## while the page scrolls under the finger) cancels the tap. A finger-down that
## only stopped a running fling is ignored too (P3ScrollContainer.halted_by_touch).
## Emulated mouse events (DEVICE_ID_EMULATION) are ignored completely: the touch
## events are the single source, so one tap can never activate twice.
## Real mouse: left press + release inside activates; wheel events are left alone.
## Keyboard: Tab focus, Enter/Space activate.

signal activated

const IconsScript := preload("res://ui/p3_icons.gd")
const ThemeScript := preload("res://ui/p3_theme.gd")

var text: String = "":
	set = set_text
var icon_kind: String = "":
	set = set_icon_kind
## normal, primary, nav, nav_active, quiet, field, danger (see P3Theme.button_box).
var style: String = "normal":
	set = set_style
var disabled: bool = false:
	set = set_disabled
## Toggle look (brass fill + drawn check mark).
var selected: bool = false:
	set = set_selected
var font_size: int = 20
var ui_scale: float = 1.0
var deadzone: float = 12.0
var left_aligned: bool = false

var _down: bool = false
var _touch_index: int = -1
var _touch_start: Vector2 = Vector2.ZERO
var _armed: bool = false
var _moved: bool = false
var _mouse_down: bool = false


func _init(label: String = "", node_name: String = "") -> void:
	text = label
	if not node_name.is_empty():
		name = node_name
	focus_mode = Control.FOCUS_ALL
	mouse_filter = Control.MOUSE_FILTER_PASS
	set_meta("p3_interactive", true)


func set_text(value: String) -> void:
	if text != value:
		text = value
		update_minimum_size()
		queue_redraw()


func set_icon_kind(value: String) -> void:
	if icon_kind != value:
		icon_kind = value
		update_minimum_size()
		queue_redraw()


func set_style(value: String) -> void:
	if style != value:
		style = value
		queue_redraw()


func set_disabled(value: bool) -> void:
	if disabled != value:
		disabled = value
		_down = false
		queue_redraw()


func set_selected(value: bool) -> void:
	if selected != value:
		selected = value
		queue_redraw()


func _notification(what: int) -> void:
	if what == NOTIFICATION_FOCUS_ENTER or what == NOTIFICATION_FOCUS_EXIT:
		queue_redraw()


func _px_font() -> int:
	return maxi(1, int(round(font_size * ui_scale)))


func _get_minimum_size() -> Vector2:
	var fs := _px_font()
	var width := 0.0
	var font := ThemeScript.font_for(style)
	if not text.is_empty():
		width += font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x
	if not icon_kind.is_empty():
		width += fs * 1.1 + (fs * 0.4 if not text.is_empty() else 0.0)
	return Vector2(width + 28.0 * ui_scale, fs * 1.3 + 16.0 * ui_scale)


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_style_box(ThemeScript.button_box(style, disabled, _down, selected, ui_scale), rect)
	if has_focus():
		draw_style_box(ThemeScript.focus_box(ui_scale), rect)
	var fs := _px_font()
	var font := ThemeScript.font_for(style)
	var color := ThemeScript.button_text_color(style, disabled, selected)
	var icon := icon_kind
	if icon.is_empty() and selected:
		icon = "check"
	var icon_w := fs * 1.1 if not icon.is_empty() else 0.0
	var text_w := font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x if not text.is_empty() else 0.0
	var gap := fs * 0.4 if icon_w > 0.0 and text_w > 0.0 else 0.0
	var total := icon_w + gap + text_w
	var x := 14.0 * ui_scale if left_aligned else (size.x - total) * 0.5
	x = maxf(x, 2.0)
	if icon_w > 0.0:
		IconsScript.draw(self, icon, Rect2(Vector2(x, (size.y - icon_w) * 0.5), Vector2(icon_w, icon_w)), color, maxf(1.5, 1.7 * ui_scale))
		x += icon_w + gap
	if text_w > 0.0:
		var baseline := (size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		draw_string(font, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, size.x - x - 2.0), fs, color)


func _canvas_position(local: Vector2) -> Vector2:
	return get_global_transform_with_canvas() * local


## True when the latest finger-down only halted a fling of an ancestor scroller.
func _halted_scroller() -> bool:
	var node := get_parent()
	while node != null:
		if "halted_by_touch" in node:
			return bool(node.get("halted_by_touch"))
		node = node.get_parent()
	return false


func _gui_input(event: InputEvent) -> void:
	if event is InputEventKey:
		if has_focus() and not disabled and event.is_action_pressed("ui_accept") and not (event as InputEventKey).echo:
			accept_event()
			activated.emit()
		return
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _touch_index == -1 and not disabled:
				_touch_index = touch.index
				_touch_start = _canvas_position(touch.position)
				_armed = not _halted_scroller()
				_moved = false
				_down = _armed
				queue_redraw()
		elif touch.index == _touch_index:
			var fire := _armed and not _moved and not touch.canceled and Rect2(Vector2.ZERO, size).has_point(touch.position)
			_touch_index = -1
			_down = false
			queue_redraw()
			if fire:
				activated.emit()
	elif event is InputEventScreenDrag:
		var drag := event as InputEventScreenDrag
		if drag.index == _touch_index and not _moved and _canvas_position(drag.position).distance_to(_touch_start) >= deadzone:
			_moved = true
			_down = false
			queue_redraw()
	elif event is InputEventMouseButton and event.device != InputEvent.DEVICE_ID_EMULATION:
		var button := event as InputEventMouseButton
		if button.button_index != MOUSE_BUTTON_LEFT:
			return  # wheel etc. keep bubbling to the scroll container
		accept_event()
		if disabled:
			return
		if button.pressed:
			_mouse_down = true
			_down = true
			queue_redraw()
		elif _mouse_down:
			_mouse_down = false
			_down = false
			queue_redraw()
			if Rect2(Vector2.ZERO, size).has_point(button.position):
				activated.emit()
