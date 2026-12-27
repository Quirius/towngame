extends RefCounted
## Provisional P3 game UI look: restrained earthy ink / wood / stone palette,
## Godot default font and StyleBoxFlat only (no external assets, no emoji or
## symbol-font dependence: every symbol is a drawn vector icon, see p3_icons.gd).
##
## All sizes below are LOGICAL pixels (the project stretches canvas_items from a
## 1280x590 base); the UI multiplies them by its ui scale (1.0 in production).
## Gains and losses never rely on colour alone: they also carry +/- signs and a
## drawn arrow, needs carry a drawn check / cross.

const BACKGROUND := Color("1c1915")  # ink
const TOPBAR := Color("251f19")
const PANEL := Color("2b261f")  # dark wood
const PANEL_RAISED := Color("373027")
const PANEL_BORDER := Color("52473a")
const STONE := Color("857e6f")
const TEXT := Color("efe6d2")  # parchment
const MUTED := Color("b9ad96")
const ACCENT := Color("d4ab5c")  # brass
const ACCENT_DARK := Color("6b5330")
const GAIN := Color("98cc82")
const LOSS := Color("f08d7a")
const WARN := Color("e8b45c")
const DANGER_FILL := Color("4a2a24")

const RESOURCE_COLORS := {
	"food": Color("cdb55c"), "wood": Color("c0864f"), "stone": Color("a9b0b3"), "coin": Color("e4c552"),
	"planks": Color("dcae74"), "research": Color("a8b8d8"),
}

const FS_CAPTION := 16
const FS_SMALL := 17
const FS_BODY := 20
const FS_TITLE := 21
const FS_NUMBER := 28
const TOUCH_TARGET := 58.0

static var _bold: Font = null
static var _boxes: Dictionary = {}


static func regular_font() -> Font:
	return ThemeDB.fallback_font


static func bold_font() -> Font:
	if _bold == null:
		var variation := FontVariation.new()
		variation.base_font = ThemeDB.fallback_font
		variation.variation_embolden = 0.5
		_bold = variation
	return _bold


## Bold for the emphasised button styles, regular otherwise.
static func font_for(style: String) -> Font:
	return bold_font() if style in ["primary", "nav_active", "field", "danger"] else regular_font()


static func box(fill: Color, border: Color, radius: float, scale: float, border_width: float = 1.0, accent_left: float = 0.0,
		margin_x: float = 14.0, margin_y: float = 10.0) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = fill
	b.border_color = border
	b.set_border_width_all(int(round(border_width * scale)) if border.a > 0.0 else 0)
	if accent_left > 0.0:
		b.border_width_left = int(round(accent_left * scale))
	b.set_corner_radius_all(int(round(radius * scale)))
	b.content_margin_left = margin_x * scale
	b.content_margin_right = margin_x * scale
	b.content_margin_top = margin_y * scale
	b.content_margin_bottom = margin_y * scale
	return b


static func focus_box(scale: float) -> StyleBoxFlat:
	var key := "focus|%s" % scale
	if not _boxes.has(key):
		var b := StyleBoxFlat.new()
		b.draw_center = false
		b.border_color = ACCENT
		b.set_border_width_all(int(maxf(2.0, round(2.0 * scale))))
		b.set_corner_radius_all(int(round(7.0 * scale)))
		_boxes[key] = b
	return _boxes[key]


## Cached background of one button state.
static func button_box(style: String, disabled: bool, down: bool, selected: bool, scale: float) -> StyleBoxFlat:
	var key := "%s|%s|%s|%s|%s" % [style, disabled, down, selected, scale]
	if _boxes.has(key):
		return _boxes[key]
	var fill := PANEL_RAISED
	var border := PANEL_BORDER
	var accent := 0.0
	var width := 1.0
	match style:
		"primary":
			fill = Color("8a6a30")
			border = ACCENT
			width = 2.0
		"nav":
			fill = PANEL
			border = Color(PANEL_BORDER, 0.0)
		"nav_active":
			fill = PANEL_RAISED
			border = ACCENT
			accent = 6.0
			width = 1.0
		"quiet":
			fill = Color(PANEL, 0.0)
			border = Color(PANEL_BORDER, 0.7)
		"field":
			fill = BACKGROUND
			border = ACCENT_DARK
			width = 2.0
		"danger":
			fill = DANGER_FILL
			border = LOSS
	if selected:
		fill = ACCENT_DARK
		border = ACCENT
		width = 2.0
	if down:
		fill = fill.lightened(0.18)
	if disabled:
		fill = Color(fill, 0.45)
		border = Color(border, 0.35)
	var b := box(fill, border, 7.0, scale, width, accent, 12.0, 8.0)
	_boxes[key] = b
	return b


static func button_text_color(style: String, disabled: bool, selected: bool) -> Color:
	if disabled:
		return Color(MUTED, 0.5)
	match style:
		"nav":
			return MUTED
		"nav_active":
			return ACCENT
		"quiet":
			return MUTED
		"danger":
			return LOSS
	return TEXT


static func build(scale: float) -> Theme:
	var t := Theme.new()
	t.default_font_size = int(round(FS_BODY * scale))
	t.set_color("font_color", "Label", TEXT)

	_label_variation(t, "MutedLabel", MUTED, FS_SMALL, false, scale)
	_label_variation(t, "CaptionLabel", MUTED, FS_CAPTION, false, scale)
	_label_variation(t, "SectionLabel", ACCENT, FS_TITLE, true, scale)
	_label_variation(t, "ValueLabel", TEXT, FS_BODY, true, scale)
	_label_variation(t, "NumberLabel", TEXT, FS_NUMBER, true, scale)
	_label_variation(t, "GainLabel", GAIN, FS_BODY, true, scale)
	_label_variation(t, "LossLabel", LOSS, FS_BODY, true, scale)
	_label_variation(t, "WarnLabel", WARN, FS_BODY, false, scale)
	_label_variation(t, "BadgeLabel", ACCENT, FS_CAPTION, true, scale)
	_label_variation(t, "DebugLabel", MUTED, FS_SMALL, false, scale)

	t.set_stylebox("panel", "Panel", box(BACKGROUND, BACKGROUND, 0.0, scale))
	_panel_variation(t, "CardPanel", box(PANEL, PANEL_BORDER, 8.0, scale))
	_panel_variation(t, "RowPanel", box(PANEL_RAISED, Color(PANEL_BORDER, 0.0), 7.0, scale, 1.0, 0.0, 12.0, 8.0))
	_panel_variation(t, "TopBarPanel", box(TOPBAR, ACCENT_DARK, 8.0, scale, 1.0, 0.0, 12.0, 6.0))
	_panel_variation(t, "NoticePanel", box(PANEL_RAISED, ACCENT_DARK, 8.0, scale, 1.0, 0.0, 12.0, 6.0))
	_panel_variation(t, "WarnPanel", box(PANEL, WARN, 8.0, scale, 2.0, 6.0))
	_panel_variation(t, "AlertPanel", box(DANGER_FILL, LOSS, 8.0, scale, 2.0))
	_panel_variation(t, "DialogPanel", box(PANEL_RAISED, ACCENT, 10.0, scale, 2.0, 0.0, 18.0, 14.0))
	_panel_variation(t, "OverlayPanel", box(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 0.0, scale))
	_panel_variation(t, "BadgePanel", box(ACCENT_DARK, ACCENT, 12.0, scale, 1.0, 0.0, 10.0, 2.0))

	t.set_stylebox("normal", "LineEdit", box(BACKGROUND, ACCENT, 7.0, scale, 2.0, 0.0, 10.0, 6.0))
	t.set_stylebox("focus", "LineEdit", focus_box(scale))
	t.set_stylebox("read_only", "LineEdit", box(PANEL, PANEL_BORDER, 7.0, scale))
	t.set_color("font_color", "LineEdit", TEXT)
	t.set_color("font_uneditable_color", "LineEdit", MUTED)
	t.set_color("caret_color", "LineEdit", ACCENT)
	t.set_color("selection_color", "LineEdit", ACCENT_DARK)
	return t


static func _label_variation(t: Theme, name: String, color: Color, size: int, bold: bool, scale: float) -> void:
	t.set_type_variation(name, "Label")
	t.set_color("font_color", name, color)
	t.set_font_size("font_size", name, int(round(size * scale)))
	if bold:
		t.set_font("font", name, bold_font())


static func _panel_variation(t: Theme, name: String, style: StyleBoxFlat) -> void:
	t.set_type_variation(name, "PanelContainer")
	t.set_stylebox("panel", name, style)
