extends Control
## Passive stacked bar: segments are [amount, Color] pairs drawn left to right in
## proportion to `total` (or to their sum when total is 0). Used for workforce use
## and housing occupancy. Never takes input.

const ThemeScript := preload("res://ui/p3_theme.gd")

var segments: Array = []
var total: int = 0
var ui_scale: float = 1.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2(60, 18)


func set_segments(new_segments: Array, new_total: int = 0) -> void:
	if new_segments != segments or new_total != total:
		segments = new_segments
		total = new_total
		queue_redraw()


func _draw() -> void:
	var full := Rect2(Vector2.ZERO, size)
	draw_rect(full, ThemeScript.BACKGROUND)
	var sum := total
	if sum <= 0:
		for s in segments:
			sum += int((s as Array)[0])
	if sum > 0:
		var x := 0.0
		for s in segments:
			var amount := int((s as Array)[0])
			if amount <= 0:
				continue
			var w := size.x * float(amount) / float(sum)
			draw_rect(Rect2(x, 0.0, maxf(w - 1.0, 1.0), size.y), (s as Array)[1] as Color)
			x += w
	draw_rect(full, ThemeScript.PANEL_BORDER, false, maxf(1.0, ui_scale))
