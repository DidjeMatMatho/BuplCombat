extends RefCounted
## Thème commun des menus.

const INK := Color("1d2433")
const PANEL := Color("273046")
const ACCENT := Color("ffd166")


static func make() -> Theme:
	var t := Theme.new()
	t.default_font_size = 24
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 22, 28))
	t.set_stylebox("normal", "Button", box(Color("3a4766"), 14, 14))
	t.set_stylebox("hover", "Button", box(Color("4b5b82"), 14, 14))
	t.set_stylebox("pressed", "Button", box(Color("2f3a55"), 14, 14))
	t.set_stylebox("disabled", "Button", box(Color("2c3448"), 14, 14))
	t.set_stylebox("focus", "Button", _outline())
	t.set_stylebox("normal", "LineEdit", box(INK, 12, 12))
	t.set_stylebox("focus", "LineEdit", _outline())
	t.set_constant("separation", "VBoxContainer", 14)
	t.set_constant("separation", "HBoxContainer", 14)
	return t


static func box(color: Color, corner: int, margin: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = color
	s.set_corner_radius_all(corner)
	s.set_content_margin_all(margin)
	return s


static func _outline() -> StyleBoxFlat:
	var s := box(Color.TRANSPARENT, 14, 12)
	s.draw_center = false
	s.border_color = ACCENT
	s.set_border_width_all(3)
	return s


static func label(text: String, size := 24, color := Color.WHITE) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func button(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	if primary:
		b.add_theme_stylebox_override("normal", box(ACCENT, 14, 14))
		b.add_theme_stylebox_override("hover", box(ACCENT.lightened(0.3), 14, 14))
		b.add_theme_stylebox_override("pressed", box(ACCENT.darkened(0.15), 14, 14))
		for state: String in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]:
			b.add_theme_color_override(state, INK)
	return b
