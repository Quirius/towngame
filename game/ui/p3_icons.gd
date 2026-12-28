extends RefCounted
## Simple vector line icons drawn with CanvasItem primitives (no fonts, no
## textures, no emoji). Each icon is laid out in a [-1, 1] unit square centred in
## the rect; y points down.
##
## Kinds: food, wood, stone, coin, people, home, check, cross, warn, up, down,
## flat, next; added for the P4 scene (unused by P3): build, pause, ap; added
## for the P8 crises (unused before P8): drought, storm, epidemic; added for
## the P9 Governance tab (unused before P9): policy; added for the P11 ledger
## polish (unused before P11): back, more, less, book, crown, gear, scales,
## laurel, calendar, hourglass, sprout, leaf, snow, info; added for the P14
## Planks (unused before P14): planks; added for the P15 Research (unused
## before P15): research; added for the P16 Geography (unused before P16):
## region.

## Every kind draw() knows (tests check that no scene asks for another one).
const KINDS: Array[String] = ["food", "wood", "stone", "coin", "people", "home", "check", "cross", "warn", "up", "down",
	"flat", "next", "build", "pause", "ap", "drought", "storm", "epidemic", "policy", "back", "more", "less", "book",
	"crown", "gear", "scales", "laurel", "calendar", "hourglass", "sprout", "leaf", "snow", "info", "planks", "research", "region"]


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
		"region":  # two hills with a river winding past them
			_line(ci, c, r, [Vector2(-0.95, 0.35), Vector2(-0.45, -0.55), Vector2(0.0, 0.05), Vector2(0.4, -0.75), Vector2(0.95, 0.35)], color, width)
			_line(ci, c, r, [Vector2(-0.95, 0.85), Vector2(-0.35, 0.55), Vector2(0.25, 0.85), Vector2(0.95, 0.6)], color, width)
		"research":  # open book with a quill across it
			_line(ci, c, r, [Vector2(-0.95, 0.75), Vector2(-0.95, -0.35), Vector2(0, -0.05), Vector2(0.95, -0.35), Vector2(0.95, 0.75),
				Vector2(0, 0.95), Vector2(-0.95, 0.75)], color, width)
			_line(ci, c, r, [Vector2(0, -0.05), Vector2(0, 0.95)], color, width)
			_line(ci, c, r, [Vector2(-0.35, 0.35), Vector2(0.75, -0.95)], color, width)
			_line(ci, c, r, [Vector2(0.75, -0.95), Vector2(0.45, -0.35), Vector2(0.05, -0.15)], color, width)
		"planks":  # three sawn boards, staggered
			for b in [[-0.95, 0.65, -0.85, -0.4], [-0.65, 0.95, -0.2, 0.25], [-0.95, 0.65, 0.45, 0.9]]:
				_line(ci, c, r, [Vector2(b[0], b[2]), Vector2(b[1], b[2]), Vector2(b[1], b[3]), Vector2(b[0], b[3]), Vector2(b[0], b[2])], color, width)
			_line(ci, c, r, [Vector2(-0.35, 0.02), Vector2(0.45, 0.02)], color, width)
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
		"back":  # arrow pointing left (leave, return)
			_line(ci, c, r, [Vector2(0.85, 0), Vector2(-0.85, 0)], color, width)
			_line(ci, c, r, [Vector2(-0.25, -0.55), Vector2(-0.85, 0), Vector2(-0.25, 0.55)], color, width)
		"more":  # chevron down: show details
			_line(ci, c, r, [Vector2(-0.6, -0.25), Vector2(0, 0.35), Vector2(0.6, -0.25)], color, width)
		"less":  # chevron up: hide details
			_line(ci, c, r, [Vector2(-0.6, 0.25), Vector2(0, -0.35), Vector2(0.6, 0.25)], color, width)
		"book":  # open chronicle: two pages on a spine
			_line(ci, c, r, [Vector2(0, -0.6), Vector2(0, 0.8)], color, width)
			_line(ci, c, r, [Vector2(0, -0.6), Vector2(-0.35, -0.8), Vector2(-0.9, -0.75), Vector2(-0.9, 0.6), Vector2(-0.35, 0.62),
				Vector2(0, 0.8)], color, width)
			_line(ci, c, r, [Vector2(0, -0.6), Vector2(0.35, -0.8), Vector2(0.9, -0.75), Vector2(0.9, 0.6), Vector2(0.35, 0.62),
				Vector2(0, 0.8)], color, width)
		"crown":  # the lord's legacy
			_line(ci, c, r, [Vector2(-0.85, 0.5), Vector2(-0.85, -0.45), Vector2(-0.42, 0.05), Vector2(0, -0.7), Vector2(0.42, 0.05),
				Vector2(0.85, -0.45), Vector2(0.85, 0.5), Vector2(-0.85, 0.5)], color, width)
			_line(ci, c, r, [Vector2(-0.85, 0.82), Vector2(0.85, 0.82)], color, width)
		"gear":  # cog: ring, hub and eight teeth
			_arc(ci, c, r, Vector2.ZERO, 0.52, 0.0, TAU, color, width)
			_arc(ci, c, r, Vector2.ZERO, 0.18, 0.0, TAU, color, width)
			for i in 8:
				var a := TAU * i / 8.0
				var d := Vector2(cos(a), sin(a))
				_line(ci, c, r, [d * 0.55, d * 0.9], color, width * 1.6)
		"scales":  # balance of Unrest and Legitimacy
			_line(ci, c, r, [Vector2(0, -0.85), Vector2(0, 0.8)], color, width)
			_line(ci, c, r, [Vector2(-0.5, 0.82), Vector2(0.5, 0.82)], color, width)
			_line(ci, c, r, [Vector2(-0.8, -0.55), Vector2(0.8, -0.55)], color, width)
			_line(ci, c, r, [Vector2(-0.8, -0.55), Vector2(-1.0, 0.05), Vector2(-0.6, 0.05), Vector2(-0.8, -0.55)], color, width)
			_line(ci, c, r, [Vector2(0.8, -0.55), Vector2(0.6, 0.05), Vector2(1.0, 0.05), Vector2(0.8, -0.55)], color, width)
		"laurel":  # score wreath: two leafy branches
			_arc(ci, c, r, Vector2(0, 0.05), 0.78, PI * 0.55, PI * 1.4, color, width)
			_arc(ci, c, r, Vector2(0, 0.05), 0.78, -PI * 0.4, PI * 0.45, color, width)
			for y in [-0.3, 0.15, 0.55]:
				var x := sqrt(maxf(0.0, 0.78 * 0.78 - (y - 0.05) * (y - 0.05)))
				_line(ci, c, r, [Vector2(-x, y), Vector2(-x + 0.32, y - 0.2)], color, width)
				_line(ci, c, r, [Vector2(x, y), Vector2(x - 0.32, y - 0.2)], color, width)
		"calendar":  # month page with binding rings
			_line(ci, c, r, [Vector2(-0.8, -0.6), Vector2(0.8, -0.6), Vector2(0.8, 0.85), Vector2(-0.8, 0.85), Vector2(-0.8, -0.6)], color, width)
			_line(ci, c, r, [Vector2(-0.8, -0.2), Vector2(0.8, -0.2)], color, width)
			_line(ci, c, r, [Vector2(-0.4, -0.88), Vector2(-0.4, -0.42)], color, width)
			_line(ci, c, r, [Vector2(0.4, -0.88), Vector2(0.4, -0.42)], color, width)
		"hourglass":  # time: the next month
			_line(ci, c, r, [Vector2(-0.6, -0.85), Vector2(0.6, -0.85)], color, width)
			_line(ci, c, r, [Vector2(-0.6, 0.85), Vector2(0.6, 0.85)], color, width)
			_line(ci, c, r, [Vector2(-0.45, -0.85), Vector2(-0.45, -0.55), Vector2(0.45, 0.55), Vector2(0.45, 0.85)], color, width)
			_line(ci, c, r, [Vector2(0.45, -0.85), Vector2(0.45, -0.55), Vector2(-0.45, 0.55), Vector2(-0.45, 0.85)], color, width)
		"sprout":  # spring: a shoot with two leaves
			_line(ci, c, r, [Vector2(0, 0.85), Vector2(0, -0.2)], color, width)
			_line(ci, c, r, [Vector2(0, 0.15), Vector2(-0.55, -0.1), Vector2(-0.75, -0.55), Vector2(-0.3, -0.4), Vector2(0, 0.15)], color, width)
			_line(ci, c, r, [Vector2(0, -0.2), Vector2(0.5, -0.5), Vector2(0.7, -0.9), Vector2(0.25, -0.78), Vector2(0, -0.2)], color, width)
			_line(ci, c, r, [Vector2(-0.6, 0.85), Vector2(0.6, 0.85)], color, width)
		"leaf":  # autumn: a falling leaf with its vein
			_line(ci, c, r, [Vector2(-0.75, 0.75), Vector2(-0.6, -0.1), Vector2(-0.1, -0.7), Vector2(0.8, -0.8), Vector2(0.7, 0.1),
				Vector2(0.1, 0.6), Vector2(-0.75, 0.75)], color, width)
			_line(ci, c, r, [Vector2(-0.9, 0.9), Vector2(0.55, -0.55)], color, width)
		"snow":  # winter: six-armed flake
			for i in 3:
				var a := PI * i / 3.0
				var d := Vector2(cos(a), sin(a)) * 0.85
				_line(ci, c, r, [-d, d], color, width)
			for side in [-1.0, 1.0]:
				_line(ci, c, r, [Vector2(-0.2, -0.62 * side), Vector2(0, -0.42 * side), Vector2(0.2, -0.62 * side)], color, width)
		"info":  # a note in the margin
			_arc(ci, c, r, Vector2.ZERO, 0.88, 0.0, TAU, color, width)
			_line(ci, c, r, [Vector2(0, -0.1), Vector2(0, 0.5)], color, width)
			_line(ci, c, r, [Vector2(0, -0.45), Vector2(0, -0.4)], color, width)


static func _line(ci: CanvasItem, c: Vector2, r: float, unit_points: Array, color: Color, width: float) -> void:
	var points := PackedVector2Array()
	for p in unit_points:
		points.append(c + (p as Vector2) * r)
	ci.draw_polyline(points, color, width, true)


static func _arc(ci: CanvasItem, c: Vector2, r: float, unit_center: Vector2, unit_radius: float, from: float, to: float,
		color: Color, width: float) -> void:
	ci.draw_arc(c + unit_center * r, unit_radius * r, from, to, 28, color, width, true)
