extends "res://ui/p3_tap_button.gd"
## The P3 touch-safe button with the P11 ledger look (p11_ledger_theme.gd).
## Input, focus, sizes and the touch/swipe rules are exactly the P3 ones;
## only the drawing differs. Primary (the Seal), number fields and danger
## buttons keep the P3 drawing. A selected toggle still draws a check mark.

const LedgerTheme := preload("res://ui/p11_ledger_theme.gd")


func _draw() -> void:
	var rect := Rect2(Vector2.ZERO, size)
	draw_style_box(LedgerTheme.button_box(style, disabled, _down, selected, ui_scale), rect)
	if has_focus():
		draw_style_box(ThemeScript.focus_box(ui_scale), rect)
	var fs := _px_font()
	var font := ThemeScript.font_for(style)
	var color := LedgerTheme.button_text_color(style, disabled, selected)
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
		var icon_color := color
		if style == "nav_active" or (style == "normal" and not disabled):
			icon_color = LedgerTheme.GOLD_SOFT if style == "normal" else LedgerTheme.GOLD
		IconsScript.draw(self, icon, Rect2(Vector2(x, (size.y - icon_w) * 0.5), Vector2(icon_w, icon_w)), icon_color, maxf(1.5, 1.7 * ui_scale))
		x += icon_w + gap
	if text_w > 0.0:
		var baseline := (size.y + font.get_ascent(fs) - font.get_descent(fs)) * 0.5
		draw_string(font, Vector2(x, baseline), text, HORIZONTAL_ALIGNMENT_LEFT, maxf(1.0, size.x - x - 2.0), fs, color)
