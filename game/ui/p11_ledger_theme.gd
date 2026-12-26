extends RefCounted
## P11 "medieval ledger" look, used only by the P11 scene (ui/p11_main_ui.gd):
## warm parchment text on charcoal and dark wood, restrained antique gold
## trim and ink rules. Built on the P3 theme (same variation names, font
## sizes and content margins, so every inherited page keeps its layout and
## every earlier scene keeps the P3 look untouched). Godot default font and
## StyleBoxFlat only; every symbol is a drawn vector icon (p3_icons.gd).
##
## Semantic colours (gain, loss, warn and the resource colours) stay the P3
## ones, and they never carry meaning alone: signs, arrows and words do.
## The Seal button (P3 "primary"), number fields and danger buttons keep the
## exact P3 look.

const ThemeScript := preload("res://ui/p3_theme.gd")

const INK := Color("15120e")  # charcoal page
const WOOD_DEEP := Color("1e1913")
const WOOD := Color("28211a")  # card wood
const WOOD_RAISED := Color("342a1f")
const RULE := Color("4c3e2d")  # ledger rule lines
const TRIM := Color("7d6239")  # antique gold trim
const GOLD := Color("d8af62")  # headings and the active tab
const GOLD_SOFT := Color("c7a35d")
const PARCHMENT := Color("f0e4c8")
const FADED := Color("c0af90")
const SELECTED_FILL := Color("5a4424")
## Styles drawn exactly as P3 draws them (Seal, number fields, danger).
const P3_STYLES: Array[String] = ["primary", "field", "danger"]

static var _kicker: Font = null
static var _boxes: Dictionary = {}


## Bold small capitals with a little letter spacing for ledger kickers.
static func kicker_font() -> Font:
	if _kicker == null:
		var variation := FontVariation.new()
		variation.base_font = ThemeDB.fallback_font
		variation.variation_embolden = 0.4
		variation.spacing_glyph = 1
		_kicker = variation
	return _kicker


static func build(scale: float) -> Theme:
	var t := ThemeScript.build(scale)
	t.set_color("font_color", "Label", PARCHMENT)
	_recolor(t, "MutedLabel", FADED)
	_recolor(t, "CaptionLabel", FADED)
	_recolor(t, "SectionLabel", GOLD)
	_recolor(t, "ValueLabel", PARCHMENT)
	_recolor(t, "NumberLabel", PARCHMENT)
	_recolor(t, "BadgeLabel", GOLD)
	_recolor(t, "DebugLabel", FADED)
	# New ledger variations (sizes from the P3 scale: no smaller type).
	_variation(t, "TitleLabel", PARCHMENT, ThemeScript.FS_TITLE + 3, ThemeScript.bold_font(), scale)
	_variation(t, "KickerLabel", GOLD_SOFT, ThemeScript.FS_CAPTION, kicker_font(), scale)
	_variation(t, "ChipLabel", PARCHMENT, ThemeScript.FS_SMALL, ThemeScript.bold_font(), scale)
	_variation(t, "ChipMutedLabel", FADED, ThemeScript.FS_SMALL, ThemeScript.bold_font(), scale)
	_variation(t, "ChipGainLabel", ThemeScript.GAIN, ThemeScript.FS_SMALL, ThemeScript.bold_font(), scale)
	_variation(t, "ChipLossLabel", ThemeScript.LOSS, ThemeScript.FS_SMALL, ThemeScript.bold_font(), scale)
	_variation(t, "ChipWarnLabel", ThemeScript.WARN, ThemeScript.FS_SMALL, ThemeScript.bold_font(), scale)
	_variation(t, "DeltaGainLabel", ThemeScript.GAIN, ThemeScript.FS_CAPTION, ThemeScript.bold_font(), scale)
	_variation(t, "DeltaLossLabel", ThemeScript.LOSS, ThemeScript.FS_CAPTION, ThemeScript.bold_font(), scale)
	_variation(t, "DeltaMutedLabel", FADED, ThemeScript.FS_CAPTION, ThemeScript.bold_font(), scale)

	t.set_stylebox("panel", "Panel", ThemeScript.box(INK, INK, 0.0, scale))
	var card := ThemeScript.box(WOOD, Color(TRIM, 0.75), 6.0, scale)
	card.border_width_top = int(maxf(2.0, round(2.0 * scale)))
	_shadow(card, scale)
	t.set_stylebox("panel", "CardPanel", card)
	var row := ThemeScript.box(WOOD_RAISED, RULE, 5.0, scale, 1.0, 0.0, 12.0, 8.0)
	row.border_width_left = 0
	row.border_width_right = 0
	row.border_width_top = 0
	t.set_stylebox("panel", "RowPanel", row)
	var top := ThemeScript.box(WOOD_DEEP, TRIM, 6.0, scale, 1.0, 0.0, 12.0, 6.0)
	top.border_width_bottom = int(maxf(2.0, round(2.0 * scale)))
	_shadow(top, scale)
	t.set_stylebox("panel", "TopBarPanel", top)
	t.set_stylebox("panel", "WarnPanel", ThemeScript.box(Color("2d2317"), ThemeScript.WARN, 6.0, scale, 1.0, 6.0))
	t.set_stylebox("panel", "DialogPanel", ThemeScript.box(WOOD_RAISED, GOLD, 8.0, scale, 2.0, 0.0, 18.0, 14.0))
	t.set_stylebox("panel", "BadgePanel", ThemeScript.box(Color("3d2e1a"), TRIM, 10.0, scale, 1.0, 0.0, 10.0, 2.0))
	_panel(t, "ChipPanel", ThemeScript.box(WOOD_DEEP, RULE, 9.0, scale, 1.0, 0.0, 8.0, 3.0))
	var note := ThemeScript.box(Color(WOOD_DEEP, 0.85), TRIM, 4.0, scale, 1.0, 3.0, 12.0, 8.0)
	note.border_width_top = 0
	note.border_width_right = 0
	note.border_width_bottom = 0
	_panel(t, "DetailsPanel", note)
	return t


static func _shadow(b: StyleBoxFlat, scale: float) -> void:
	b.shadow_color = Color(0, 0, 0, 0.35)
	b.shadow_size = int(round(3.0 * scale))
	b.shadow_offset = Vector2(0.0, round(1.5 * scale))


static func _recolor(t: Theme, name: String, color: Color) -> void:
	t.set_color("font_color", name, color)


static func _variation(t: Theme, name: String, color: Color, size: int, font: Font, scale: float) -> void:
	t.set_type_variation(name, "Label")
	t.set_color("font_color", name, color)
	t.set_font_size("font_size", name, int(round(size * scale)))
	t.set_font("font", name, font)


static func _panel(t: Theme, name: String, style: StyleBoxFlat) -> void:
	t.set_type_variation(name, "PanelContainer")
	t.set_stylebox("panel", name, style)


## Cached background of one ledger button state (P3 boxes for P3_STYLES).
static func button_box(style: String, disabled: bool, down: bool, selected: bool, scale: float) -> StyleBoxFlat:
	if style in P3_STYLES:
		return ThemeScript.button_box(style, disabled, down, selected, scale)
	var key := "%s|%s|%s|%s|%s" % [style, disabled, down, selected, scale]
	if _boxes.has(key):
		return _boxes[key]
	var fill := WOOD_RAISED
	var border := Color(TRIM, 0.8)
	var accent := 0.0
	var width := 1.0
	match style:
		"nav":
			fill = Color(WOOD, 0.6)
			border = Color(RULE, 0.0)
		"nav_active":
			fill = Color("3b2f21")
			border = GOLD
			accent = 5.0
		"quiet":
			fill = Color(WOOD, 0.0)
			border = Color(RULE, 0.95)
	if selected:
		fill = SELECTED_FILL
		border = GOLD
		width = 2.0
	if down:
		fill = fill.lightened(0.15)
	if disabled:
		fill = Color(fill, fill.a * 0.45)
		border = Color(border, border.a * 0.35)
	var b := ThemeScript.box(fill, border, 5.0, scale, width, accent, 12.0, 8.0)
	_boxes[key] = b
	return b


static func button_text_color(style: String, disabled: bool, selected: bool) -> Color:
	if style in P3_STYLES:
		return ThemeScript.button_text_color(style, disabled, selected)
	if disabled:
		return Color(FADED, 0.5)
	match style:
		"nav", "quiet":
			return FADED
		"nav_active":
			return GOLD
	return PARCHMENT
