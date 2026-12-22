class_name UiTheme
extends RefCounted
## Dark, understated, medieval-inspired palette for the P1 management UI.
## Built from Godot's default font and StyleBoxFlat only (no external assets).
## All sizes are multiplied by the UI scale so touch targets stay physically
## large on high-density phone screens.

const BACKGROUND := Color("1b1915")
const PANEL := Color("27231e")
const PANEL_BORDER := Color("4a4134")
const HEADER := Color("312a21")
const TEXT := Color("e9e1d1")
const MUTED := Color("aca290")
const ACCENT := Color("c9a465")
const ACCENT_DARK := Color("6e5530")
const WARNING := Color("e0a060")
const ERROR := Color("e5796a")
const BUTTON := Color("3a3229")
const BUTTON_HOVER := Color("4a3f33")
const BUTTON_PRESSED := Color("5a4c3b")
const BUTTON_DISABLED := Color("2a2621")

const BASE_FONT_SIZE := 19
const TOUCH_TARGET := 56.0


static func build(scale: float) -> Theme:
	var theme := Theme.new()
	theme.default_font_size = int(round(BASE_FONT_SIZE * scale))

	theme.set_stylebox("panel", "Panel", _box(BACKGROUND, BACKGROUND, 0, scale))
	theme.set_stylebox("panel", "PanelContainer", _box(PANEL, PANEL_BORDER, 6, scale))
	theme.set_type_variation("HeaderPanel", "PanelContainer")
	theme.set_stylebox("panel", "HeaderPanel", _box(HEADER, ACCENT_DARK, 6, scale))
	theme.set_type_variation("OverlayPanel", "PanelContainer")
	theme.set_stylebox("panel", "OverlayPanel", _box(Color(0, 0, 0, 0.72), Color(0, 0, 0, 0), 0, scale))
	theme.set_type_variation("DialogPanel", "PanelContainer")
	theme.set_stylebox("panel", "DialogPanel", _box(HEADER, ACCENT, 8, scale))

	theme.set_color("font_color", "Label", TEXT)
	theme.set_type_variation("TitleLabel", "Label")
	theme.set_color("font_color", "TitleLabel", ACCENT)
	theme.set_font_size("font_size", "TitleLabel", int(round(24 * scale)))
	theme.set_type_variation("SectionLabel", "Label")
	theme.set_color("font_color", "SectionLabel", ACCENT)
	theme.set_type_variation("MutedLabel", "Label")
	theme.set_color("font_color", "MutedLabel", MUTED)
	theme.set_type_variation("ErrorLabel", "Label")
	theme.set_color("font_color", "ErrorLabel", ERROR)
	theme.set_type_variation("WarningLabel", "Label")
	theme.set_color("font_color", "WarningLabel", WARNING)

	theme.set_stylebox("normal", "Button", _box(BUTTON, PANEL_BORDER, 6, scale))
	theme.set_stylebox("hover", "Button", _box(BUTTON_HOVER, ACCENT_DARK, 6, scale))
	theme.set_stylebox("pressed", "Button", _box(BUTTON_PRESSED, ACCENT, 6, scale))
	theme.set_stylebox("disabled", "Button", _box(BUTTON_DISABLED, BUTTON_DISABLED, 6, scale))
	theme.set_stylebox("focus", "Button", _focus_box(scale))
	theme.set_color("font_color", "Button", TEXT)
	theme.set_color("font_hover_color", "Button", TEXT)
	theme.set_color("font_pressed_color", "Button", TEXT)
	theme.set_color("font_focus_color", "Button", TEXT)
	theme.set_color("font_disabled_color", "Button", Color(MUTED, 0.55))

	theme.set_type_variation("PrimaryButton", "Button")
	theme.set_stylebox("normal", "PrimaryButton", _box(ACCENT_DARK, ACCENT, 6, scale))
	theme.set_stylebox("hover", "PrimaryButton", _box(Color("82653a"), ACCENT, 6, scale))
	theme.set_stylebox("pressed", "PrimaryButton", _box(Color("957444"), ACCENT, 6, scale))

	theme.set_stylebox("normal", "LineEdit", _box(BACKGROUND, PANEL_BORDER, 4, scale))
	theme.set_stylebox("focus", "LineEdit", _focus_box(scale))
	theme.set_stylebox("read_only", "LineEdit", _box(BUTTON_DISABLED, BUTTON_DISABLED, 4, scale))
	theme.set_color("font_color", "LineEdit", TEXT)
	theme.set_color("font_uneditable_color", "LineEdit", MUTED)
	return theme


static func _box(color: Color, border: Color, radius: int, scale: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.border_color = border
	box.set_border_width_all(1 if border.a > 0.0 else 0)
	box.set_corner_radius_all(int(round(radius * scale)))
	box.content_margin_left = 12 * scale
	box.content_margin_right = 12 * scale
	box.content_margin_top = 8 * scale
	box.content_margin_bottom = 8 * scale
	return box


static func _focus_box(scale: float) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.draw_center = false
	box.border_color = ACCENT
	box.set_border_width_all(int(max(2.0, round(2 * scale))))
	box.set_corner_radius_all(int(round(6 * scale)))
	return box
