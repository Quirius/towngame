extends RefCounted
## Simple vector line icons drawn with CanvasItem primitives (no fonts, no
## textures, no emoji). Each icon is laid out in a [-1, 1] unit square centred in
## the rect; y points down.
##
## Kinds: food, wood, stone, coin, people, home, check, cross, warn, up, down,
## flat, next; added for the P4 scene (unused by P3): build, pause, ap; added
## for the P8 crises (unused before P8): drought, storm, epidemic; added for
## the P9 Governance tab (unused before P9): policy.


static func draw(ci: CanvasItem, kind: String, rect: Rect2, color: Color, width: float) -> void:
	var r := minf(rect.size.x, rect.size.y) * 0.5 * 0.9
	var c := rect.get_center()
	match kind:
		"food":  # wheat ear
			_line(ci, c, r, [Vector2(0, 0.95), Vector2(0, -0.95)], color, width)
			for y in [0.3, -0.1, -0.5]:
				_line(ci, c, r, [Vector2(0, y), Vector2(-0.5, y - 0.4)], color, width)
				_line(ci, c, r, [Vector2(0, y), Vector2(0.5, y - 0.4)], color, width)
		"wood":  # log end with rings
			_arc(ci, c, r, Vector2.ZERO, 0.88, 0.0, TAU, color, width)
			_arc(ci, c, r, Vector2.ZERO, 0.52, 0.2, TAU - 0.9, color, width)
			_arc(ci, c, r, Vector2.ZERO, 0.16, 0.0, TAU, color, width)
		"stone":  # faceted rock
			_line(ci, c, r, [Vector2(-0.95, 0.6), Vector2(-0.65, -0.35), Vector2(-0.1, -0.85), Vector2(0.55, -0.6),
				Vector2(0.95, 0.1), Vector2(0.75, 0.6), Vector2(-0.95, 0.6)], color, width)
			_line(ci, c, r, [Vector2(-0.65, -0.35), Vector2(-0.05, 0.0), Vector2(0.55, -0.6)], color, width)
			_line(ci, c, r, [Vector2(-0.05, 0.0), Vector2(0.1, 0.6)], color, width)
		"coin":
			_arc(ci, c, r, Vector2.ZERO, 0.9, 0.0, TAU, color, width)
			_arc(ci, c, r, Vector2.ZERO, 0.55, 0.0, TAU, color, width)
			_line(ci, c, r, [Vector2(0, -0.25), Vector2(0, 0.25)], color, width)
		"people":
			_arc(ci, c, r, Vector2(0, -0.5), 0.34, 0.0, TAU, color, width)
			_arc(ci, c, r, Vector2(0, 0.95), 0.85, PI * 1.12, PI * 1.88, color, width)
		"home":
			_line(ci, c, r, [Vector2(-0.8, 0.85), Vector2(-0.8, -0.05), Vector2(0, -0.85), Vector2(0.8, -0.05),
				Vector2(0.8, 0.85), Vector2(-0.8, 0.85)], color, width)
			_line(ci, c, r, [Vector2(-0.2, 0.85), Vector2(-0.2, 0.3), Vector2(0.2, 0.3), Vector2(0.2, 0.85)], color, width)
		"check":
			_line(ci, c, r, [Vector2(-0.75, 0.05), Vector2(-0.2, 0.62), Vector2(0.78, -0.55)], color, width)
		"cross":
			_line(ci, c, r, [Vector2(-0.65, -0.65), Vector2(0.65, 0.65)], color, width)
			_line(ci, c, r, [Vector2(0.65, -0.65), Vector2(-0.65, 0.65)], color, width)
		"warn":
			_line(ci, c, r, [Vector2(0, -0.85), Vector2(0.95, 0.75), Vector2(-0.95, 0.75), Vector2(0, -0.85)], color, width)
			_line(ci, c, r, [Vector2(0, -0.3), Vector2(0, 0.25)], color, width)
			_line(ci, c, r, [Vector2(0, 0.5), Vector2(0, 0.54)], color, width)
		"up":
			_line(ci, c, r, [Vector2(0, 0.8), Vector2(0, -0.8)], color, width)
			_line(ci, c, r, [Vector2(-0.55, -0.25), Vector2(0, -0.85), Vector2(0.55, -0.25)], color, width)
		"down":
			_line(ci, c, r, [Vector2(0, -0.8), Vector2(0, 0.8)], color, width)
			_line(ci, c, r, [Vector2(-0.55, 0.25), Vector2(0, 0.85), Vector2(0.55, 0.25)], color, width)
		"flat":
			_line(ci, c, r, [Vector2(-0.7, 0), Vector2(0.7, 0)], color, width)
		"next":
			_line(ci, c, r, [Vector2(-0.85, 0), Vector2(0.85, 0)], color, width)
			_line(ci, c, r, [Vector2(0.25, -0.55), Vector2(0.85, 0), Vector2(0.25, 0.55)], color, width)
		"build":  # hammer
			_line(ci, c, r, [Vector2(-0.75, 0.85), Vector2(0.25, -0.15)], color, width)
			_line(ci, c, r, [Vector2(-0.15, -0.55), Vector2(0.35, -0.95), Vector2(0.95, -0.35), Vector2(0.55, 0.05),
				Vector2(-0.15, -0.55)], color, width)
		"pause":
			_line(ci, c, r, [Vector2(-0.35, -0.7), Vector2(-0.35, 0.7)], color, width)
			_line(ci, c, r, [Vector2(0.35, -0.7), Vector2(0.35, 0.7)], color, width)
		"ap":  # action point token: diamond with a centre mark
			_line(ci, c, r, [Vector2(0, -0.9), Vector2(0.9, 0), Vector2(0, 0.9), Vector2(-0.9, 0), Vector2(0, -0.9)], color, width)
			_arc(ci, c, r, Vector2.ZERO, 0.22, 0.0, TAU, color, width)
		"drought":  # sun with rays
			_arc(ci, c, r, Vector2.ZERO, 0.38, 0.0, TAU, color, width)
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector2(cos(a), sin(a))
				_line(ci, c, r, [d * 0.58, d * 0.92], color, width)
		"storm":  # cloud with a lightning bolt
			_arc(ci, c, r, Vector2(-0.35, -0.25), 0.35, PI * 0.5, PI * 1.6, color, width)
			_arc(ci, c, r, Vector2(0.15, -0.4), 0.42, PI * 1.05, PI * 1.95, color, width)
			_line(ci, c, r, [Vector2(-0.7, 0.1), Vector2(0.75, 0.1)], color, width)
			_line(ci, c, r, [Vector2(0.1, 0.1), Vector2(-0.15, 0.5), Vector2(0.15, 0.5), Vector2(-0.1, 0.95)], color, width)
		"epidemic":  # medical cross in a circle
			_arc(ci, c, r, Vector2.ZERO, 0.88, 0.0, TAU, color, width)
			_line(ci, c, r, [Vector2(0, -0.5), Vector2(0, 0.5)], color, width)
			_line(ci, c, r, [Vector2(-0.5, 0), Vector2(0.5, 0)], color, width)
		"policy":  # decree sheet with text lines and a seal
			_line(ci, c, r, [Vector2(-0.7, -0.9), Vector2(0.5, -0.9), Vector2(0.7, -0.7), Vector2(0.7, 0.9),
				Vector2(-0.7, 0.9), Vector2(-0.7, -0.9)], color, width)
			for y in [-0.5, -0.2, 0.1]:
				_line(ci, c, r, [Vector2(-0.4, y), Vector2(0.4, y)], color, width)
			_arc(ci, c, r, Vector2(0.15, 0.55), 0.2, 0.0, TAU, color, width)


static func _line(ci: CanvasItem, c: Vector2, r: float, unit_points: Array, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for p in unit_points:
		points.append(c + (p as Vector2) * r)
	ci.draw_polyline(points, color, width, true)


static func _arc(ci: CanvasItem, c: Vector2, r: float, unit_center: Vector2, unit_radius: float, from: float, to: float,
		color: Color, width: float) -> void:
	ci.draw_arc(c + unit_center * r, unit_radius * r, from, to, 28, color, width, true)
