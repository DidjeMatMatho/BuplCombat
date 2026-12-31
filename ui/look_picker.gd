extends HBoxContainer
## Choix de la couleur et du chapeau, avec aperçu du slime.

signal changed(hat: int, color: int)

const Ink = preload("res://ui/ink.gd")
const Hats = preload("res://ui/hats.gd")
const Style = preload("res://ui/style.gd")

var _preview: Control
var _label: Label
var _hat := 0
var _color := 0
var _clock := 0.0


func _init() -> void:
	add_theme_constant_override("separation", 8)
	_preview = Control.new()
	_preview.custom_minimum_size = Vector2(96, 92)
	_preview.draw.connect(_draw_preview)
	add_child(_preview)
	for part: Array in [["Chapeau", 1, 0], ["Couleur", 0, 1]]:
		add_child(_centered(Style.button("‹", _step.bind(-part[1], -part[2]))))
		var l := Style.label(part[0], 28)
		# La place du nom le plus long, pour que les flèches ne bougent pas.
		var widest := 0.0
		for text: String in (Hats.LIST if part[1] else [part[0]]):
			widest = maxf(widest, Style.REGULAR.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x)
		l.custom_minimum_size.x = ceilf(widest) + 4.0
		l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		add_child(_centered(l))
		if part[1]:
			_label = l
		add_child(_centered(Style.button("›", _step.bind(part[1], part[2]))))


func _centered(c: Control) -> Control:
	c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return c


func show_look(hat: int, color: int) -> void:
	_hat = hat
	_color = color
	_label.text = Hats.LIST[hat]


func _step(hat: int, color: int) -> void:
	_hat = posmod(_hat + hat, Hats.LIST.size())
	if color:
		# Saute les couleurs déjà prises par les autres.
		for i in Net.COLORS.size():
			_color = posmod(_color + color, Net.COLORS.size())
			if not Net.players.keys().any(func(id: int) -> bool: return id != Net.my_id() and Net.players[id]["color"] == _color):
				break
	show_look(_hat, _color)
	changed.emit(_hat, _color)


func _process(delta: float) -> void:
	if is_visible_in_tree():
		_clock += delta
		_preview.queue_redraw()


func _draw_preview() -> void:
	draw_slime(_preview, Vector2(48, 64), 25.0, Net.COLORS[_color], _hat, _clock)


## Slime des menus : même recette que dans game/view.gd, posé au sol.
static func draw_slime(ci: CanvasItem, c: Vector2, r: float, color: Color, hat: int, clock: float, look := Vector2.ZERO, mood := 0, face := -1) -> void:
	var wave := sin(clock * 3.0) * 0.035
	var pts := PackedVector2Array()
	var lit := PackedVector2Array()
	for i in 32:
		var t := i * TAU / 32.0
		var y := sin(t)
		y = -pow(-y, 0.45) if y < 0.0 else y * (1.0 - wave)
		var d := Vector2(cos(t) * (1.08 + wave), -y) * r
		pts.append(c + d)
		lit.append(c + d * 0.86 + Vector2(-0.09, -0.1) * r)
	Ink.shape(ci, pts, color.darkened(0.2), clampf(r * 0.13, 2.5, 7.0))
	ci.draw_colored_polygon(lit, color)
	Ink.face(ci, face if face >= 0 else Net.COLORS.find(color), c, r, Vector2.UP, look, mood, fposmod(clock, 4.1) < 0.12)
	Hats.draw(ci, hat, c + Vector2(0, -r * 0.86 * (1.0 - wave)), Vector2.UP, r, 1.0, clock)
