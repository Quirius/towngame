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


func _gui_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var touch := event as InputEventScreenTouch
		if touch.pressed:
			if _touch_index == -1:
				_touch_index = touch.index
				_touch_start = touch.position
				_scroll_start = scroll_vertical
				_dragging = false
		elif touch.index == _touch_index:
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
		accept_event()
	elif event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		accept_event()


func is_touch_dragging() -> bool:
	return _dragging
