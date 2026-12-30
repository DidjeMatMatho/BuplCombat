extends RefCounted
## Thème commun des menus : encre sur aplats de couleur.

const Ink = preload("res://ui/ink.gd")
const InkBox = preload("res://ui/ink_box.gd")
const BOLD = preload("res://ui/fonts/LondrinaSolid-Black.ttf")
const REGULAR = preload("res://ui/fonts/LondrinaSolid-Regular.ttf")

const INK := Ink.INK
const PAPER := Ink.PAPER
const PANEL := Color("e6bf45")  ## Moutarde des écrans de menu.
const ACCENT := Color("a82f27") ## Rouge brique, réservé à ce qu'il faut voir.
const SOFT := Color("65532a")

const FONT_STATES: Array[String] = ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_hover_pressed_color"]


static func make() -> Theme:
	var t := Theme.new()
	t.default_font = REGULAR
	t.default_font_size = 32
	t.set_stylebox("panel", "PanelContainer", box(PANEL, 44))
	t.set_stylebox("normal", "Button", _paper(PAPER, 5.0))
	t.set_stylebox("hover", "Button", _paper(Color("ffffff"), 8.0))
	t.set_stylebox("pressed", "Button", _paper(Color("e5dcc3"), 1.0))
	t.set_stylebox("disabled", "Button", box(Color(PAPER, 0.35), 10))
	var focus := box(Color.TRANSPARENT, 10)
	focus.underline = true
	t.set_stylebox("focus", "Button", focus)
	for s in FONT_STATES:
		t.set_color(s, "Button", INK)
	t.set_color("font_disabled_color", "Button", Color(INK, 0.5))
	var edit := box(PAPER, 12)
	edit.line = 4.0
	t.set_stylebox("normal", "LineEdit", edit)
	t.set_stylebox("focus", "LineEdit", focus)
	t.set_color("font_color", "LineEdit", INK)
	t.set_color("caret_color", "LineEdit", INK)
	t.set_color("font_placeholder_color", "LineEdit", Color(INK, 0.5))
	t.set_stylebox("slider", "HSlider", _bar(Color(INK, 0.3)))
	t.set_stylebox("grabber_area", "HSlider", _bar(INK))
	t.set_stylebox("grabber_area_highlight", "HSlider", _bar(ACCENT))
	for key: String in ["grabber", "grabber_highlight"]:
		t.set_icon(key, "HSlider", _knob())
	t.set_constant("separation", "VBoxContainer", 14)
	t.set_constant("separation", "HBoxContainer", 14)
	return t


static func box(color: Color, margin: int) -> InkBox:
	var s := InkBox.new()
	s.fill = color
	s.set_content_margin_all(margin)
	return s


static func _paper(color: Color, drop: float) -> InkBox:
	var s := box(color, 10)
	s.line = 3.5
	s.drop = drop
	s.content_margin_left = 20
	s.content_margin_right = 20
	return s


static func _bar(color: Color) -> InkBox:
	var s := box(color, 0)
	s.content_margin_top = 4
	s.content_margin_bottom = 4
	return s


static func _knob() -> ImageTexture:
	var img := Image.create(16, 34, false, Image.FORMAT_RGBA8)
	img.fill(INK)
	img.fill_rect(Rect2i(4, 4, 8, 26), PAPER)
	return ImageTexture.create_from_image(img)


static func label(text: String, size := 32, color := INK) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l


static func title(text: String, size := 80) -> Label:
	var l := label(text, size)
	l.add_theme_font_override("font", BOLD)
	l.add_theme_constant_override("line_spacing", -10)
	return l


static func button(text: String, action: Callable, primary := false) -> Button:
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	if primary:
		b.add_theme_font_override("font", BOLD)
		b.add_theme_font_size_override("font_size", 40)
		tint_button(b, ACCENT)
	return b


## Choix actif ou action principale : aplat plein, texte clair.
static func tint_button(b: Button, color: Color) -> void:
	b.add_theme_stylebox_override("normal", _paper(color, 5.0))
	b.add_theme_stylebox_override("hover", _paper(color.lightened(0.12), 8.0))
	b.add_theme_stylebox_override("pressed", _paper(color.darkened(0.15), 1.0))
	for s in FONT_STATES:
		b.add_theme_color_override(s, PAPER)


static func untint_button(b: Button) -> void:
	for s: String in ["normal", "hover", "pressed"]:
		b.remove_theme_stylebox_override(s)
	for s in FONT_STATES:
		b.remove_theme_color_override(s)


## Bouton sans boîte, souligné au survol.
static func plain(b: Button) -> Button:
	var empty := box(Color.TRANSPARENT, 6)
	var hover := box(Color.TRANSPARENT, 6)
	hover.underline = true
	b.add_theme_stylebox_override("normal", empty)
	b.add_theme_stylebox_override("hover", hover)
	b.add_theme_stylebox_override("pressed", hover)
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	return b


static func focus_first(root: Node) -> void:
	for c in root.find_children("*", "Button", true, false):
		if c.is_visible_in_tree() and not c.disabled:
			c.grab_focus()
			return
