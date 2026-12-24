extends Control
## Passive vector icon (never takes input; touches pass through to the scroll
## container). See p3_icons.gd for the kinds.

const IconsScript := preload("res://ui/p3_icons.gd")

var kind: String = ""
var color: Color = Color.WHITE
var line_width: float = 2.0


func _init(icon_kind: String = "", icon_color: Color = Color.WHITE, icon_size: float = 24.0, width: float = 2.0) -> void:
	kind = icon_kind
	color = icon_color
	line_width = width
	custom_minimum_size = Vector2(icon_size, icon_size)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size_flags_vertical = Control.SIZE_SHRINK_CENTER


func set_icon(icon_kind: String, icon_color: Color) -> void:
	if kind != icon_kind or color != icon_color:
		kind = icon_kind
		color = icon_color
		queue_redraw()


func _draw() -> void:
	IconsScript.draw(self, kind, Rect2(Vector2.ZERO, size), color, line_width)
