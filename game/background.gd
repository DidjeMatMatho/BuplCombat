extends Node2D
## Décor de fond : un ciel uni, deux plans de relief et un objet propre à chaque arène.
## Tout est dessiné une seule fois, puis seulement déplacé pour la parallaxe.

const Ink = preload("res://ui/ink.gd")
const Maps = preload("res://game/maps.gd")
const SIZE := Vector2(1920, 1080)

var offset := Vector2.ZERO      ## Regard, pour la parallaxe.
var _name := ""
var _theme: Dictionary = Maps.THEMES["prairie"]
var _clock := 0.0
var _sky: Node2D
var _clouds: Array[Node2D] = []
var _far: Node2D
var _near: Node2D
var _air: Node2D
var _paper: ColorRect          ## Rend irrégulier le trait de tout le décor.
var _wheel: Node2D              ## Seul élément mobile : les ailes du moulin.
var _motes: Array[Dictionary] = []


func _ready() -> void:
	_sky = _layer(_draw_sky)
	for i in 3:
		_clouds.append(_layer(_draw_cloud.bind(i)))
	_far = _layer(_draw_far)
	_wheel = _layer(_draw_wheel)
	_near = _layer(_draw_near)
	_air = _layer(_draw_air)
	_paper = ColorRect.new()
	_paper.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_paper.position = Vector2(-250, -250)
	_paper.size = SIZE + Vector2(500, 500)
	add_child(_paper)
	Settings.changed.connect(func(key: String) -> void:
		if key in ["quality", "decor_motion"]:
			_repaint())
	set_theme_name("prairie")


func _layer(paint: Callable) -> Node2D:
	var n := Node2D.new()
	n.draw.connect(paint)
	add_child(n)
	return n


func palette() -> Dictionary:
	return _theme


func set_theme_name(theme_name: String) -> void:
	if theme_name == _name:
		return
	_name = theme_name
	_theme = Maps.THEMES[theme_name]
	_motes.clear()
	for i in 16 if _theme["air"] else 0:
		_motes.append({"pos": Vector2(randf() * SIZE.x, randf() * SIZE.y), "phase": randf() * TAU, "size": randf_range(0.7, 1.4)})
	_repaint()


func _repaint() -> void:
	for c: CanvasItem in get_children():
		c.queue_redraw()
	for c in _clouds:
		c.visible = _name in ["prairie", "couchant", "foret", "temple", "banquise", "crepuscule"]
	_wheel.visible = _name == "crepuscule"
	# Des flocons immobiles en l'air seraient étranges : on les retire.
	_air.visible = Settings.quality() > 0 and Settings.get_value("decor_motion") > 0.0
	_paper.visible = Settings.quality() > 0


func set_boil(material_: ShaderMaterial) -> void:
	_paper.material = material_


func _process(delta: float) -> void:
	var life: float = Settings.get_value("decor_motion")
	delta *= life
	_clock += delta
	for i in _clouds.size():
		_clouds[i].position = Vector2(fposmod([300.0, 1010.0, 1720.0][i] + _clock * (3.0 + i), SIZE.x + 700.0) - 350.0, [190.0, 330.0, 130.0][i])
	_far.position = -offset * 0.012 * life
	_near.position = -offset * 0.026 * life
	if _paper.material:
		# Le bruit suit le relief : il ne glisse pas dessus.
		(_paper.material as ShaderMaterial).set_shader_parameter("slide", _far.position + Vector2(250, 250))
	_wheel.position = Vector2(1432, 508) + _far.position
	_wheel.rotation = _clock * 0.25
	if _motes.is_empty() or not _air.visible:
		return
	var fall: Vector2 = {"neige": Vector2(-24, 74), "feuilles": Vector2(-70, 62), "braises": Vector2(14, -84)}[_theme["air"]]
	for m in _motes:
		var p: Vector2 = m["pos"] + (fall * m["size"] + Vector2(sin(_clock * 1.3 + m["phase"]) * 30.0, 0)) * delta
		m["pos"] = Vector2(wrapf(p.x, -30, SIZE.x + 30), wrapf(p.y, -30, SIZE.y + 30))
	_air.queue_redraw()


# --- Ciel --------------------------------------------------------------------

func _draw_sky() -> void:
	var light: Color = _theme["light"]
	_sky.draw_rect(Rect2(-250, -250, SIZE.x + 500, SIZE.y + 500), _theme["sky"])
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	match _name:
		"espace":
			for i in 46:
				var p := Vector2(rng.randf() * SIZE.x, rng.randf() * SIZE.y * 0.8)
				var s := rng.randf_range(2.0, 6.0)
				if i % 6 == 0:
					Ink.stroke(_sky, p - Vector2(s * 2.2, 0), p + Vector2(s * 2.2, 0), 3.0, light)
					Ink.stroke(_sky, p - Vector2(0, s * 2.2), p + Vector2(0, s * 2.2), 3.0, light)
				else:
					_sky.draw_circle(p, s * 0.5, light)
			var c := Vector2(1500, 230)
			_sky.draw_colored_polygon(Ink.blot(c, 150, 3, 30), light)
			for i in 3:
				var y := -70.0 + i * 62.0
				var w := sqrt(148.0 * 148.0 - y * y)
				Ink.stroke(_sky, c + Vector2(-w, y), c + Vector2(w * 0.8, y + 14), 20.0 + i * 5.0, light.darkened(0.2))
		"crepuscule":
			var moon := Ink.blot(Vector2(380, 210), 74, 1, 26)
			_sky.draw_colored_polygon(moon, light)
			_sky.draw_colored_polygon(Ink.blot(Vector2(414, 190), 66, 4, 26), _theme["sky"])
		"neon": _sky.draw_colored_polygon(Ink.blot(Vector2(520, 250), 96, 2, 28), light)
		"volcan", "bonbon": pass
		"couchant": _sky.draw_colored_polygon(Ink.blot(Vector2(700, 640), 210, 5, 34), light)
		_: _sky.draw_colored_polygon(Ink.blot(Vector2(1560, 190), 62, 2, 26), light)


func _draw_cloud(i: int) -> void:
	var bumps: Array = [
		[Vector2(-120, 6), Vector2(-104, -22), Vector2(-62, -30), Vector2(-40, -62), Vector2(8, -70), Vector2(38, -40), Vector2(92, -38), Vector2(126, -6), Vector2(120, 8)],
		[Vector2(-90, 4), Vector2(-76, -26), Vector2(-30, -34), Vector2(0, -20), Vector2(34, -48), Vector2(70, -28), Vector2(84, 4)],
		[Vector2(-160, 5), Vector2(-140, -16), Vector2(-90, -20), Vector2(-66, -44), Vector2(-20, -40), Vector2(10, -20), Vector2(80, -26), Vector2(150, -8), Vector2(158, 6)],
	][i]
	var pts := PackedVector2Array()
	for k in bumps.size() - 1:
		# Chaque bosse est un petit arc entre deux points posés à la main.
		var a: Vector2 = bumps[k]
		var b: Vector2 = bumps[k + 1]
		var out := (b - a).orthogonal() * 0.28
		for t in 5:
			pts.append(a.lerp(b, t / 5.0) + out * sin(PI * t / 5.0))
	pts.append(bumps[-1])
	_clouds[i].draw_colored_polygon(pts, _theme["light"])


# --- Reliefs -----------------------------------------------------------------

func _ground(n: Node2D, tops: Array, color: Color) -> void:
	var pts := PackedVector2Array([Vector2(-250, 1300)])
	for i in tops.size():
		pts.append(Vector2(-150.0 + i * 2220.0 / (tops.size() - 1), tops[i]))
	pts.append(Vector2(2170, 1300))
	n.draw_colored_polygon(pts, color)


## Colline douce passant par quelques hauteurs choisies.
func _hill(n: Node2D, tops: Array, color: Color) -> void:
	var smooth := []
	for i in tops.size() - 1:
		for t in 8:
			smooth.append(lerpf(tops[i], tops[i + 1], smoothstep(0.0, 1.0, t / 8.0)))
	smooth.append(tops[-1])
	_ground(n, smooth, color)


func _marks(n: Node2D, area: Rect2, count: int, color: Color, lean := Vector2(26, -9)) -> void:
	if Settings.quality() == 0:
		return
	var rng := RandomNumberGenerator.new()
	rng.seed = count * 31 + int(area.position.x)
	for i in count:
		var p := area.position + Vector2(rng.randf(), rng.randf()) * area.size
		Ink.stroke(n, p, p + lean * rng.randf_range(0.7, 1.5), 5.0, color)


func _draw_far() -> void:
	var c: Color = _theme["far"]
	var n := _far
	var dark := c.darkened(0.16)
	match _name:
		"prairie":
			_hill(n, [760, 690, 740, 640, 700, 770, 700], c)
			# Une ligne électrique traverse la campagne.
			var tops: Array[Vector2] = [Vector2(-80, 560), Vector2(420, 500), Vector2(960, 450), Vector2(1450, 520), Vector2(2010, 480)]
			for i in tops.size():
				var p := tops[i]
				n.draw_line(p, p + Vector2(-20, 290), dark, 6.0, true)
				n.draw_line(p, p + Vector2(20, 290), dark, 6.0, true)
				for y: float in [26.0, 58.0]:
					n.draw_line(p + Vector2(-46, y), p + Vector2(46, y - 4), dark, 6.0, true)
				for y: float in [70.0, 130.0, 200.0]:
					n.draw_line(p + Vector2(-y * 0.07, y), p + Vector2((y + 60) * 0.07, y + 60), dark, 4.0, true)
				if i > 0:
					for side: float in [-44.0, 44.0]:
						var wire := PackedVector2Array()
						for t in 13:
							var u := t / 12.0
							wire.append(tops[i - 1].lerp(p, u) + Vector2(side, 28 + sin(u * PI) * 46.0))
						n.draw_polyline(wire, dark, 2.5, true)
		"couchant":
			_ground(n, [800, 800, 740, 740, 690, 690, 770, 770, 720, 720, 800, 800, 750, 750], c)
			# Deux grues de chantier : ce sont elles qui tiennent les ascenseurs.
			for g: Array in [[330.0, 210.0, 1.0], [1610.0, 150.0, -1.0]]:
				var x: float = g[0]
				var y: float = g[1]
				var d: float = g[2]
				n.draw_line(Vector2(x - 14, y), Vector2(x - 14, 900), c, 7.0)
				n.draw_line(Vector2(x + 14, y), Vector2(x + 14, 900), c, 7.0)
				for k in 11:
					n.draw_line(Vector2(x - 14, y + 30 + k * 54), Vector2(x + 14, y + 58 + k * 54), c, 4.0, true)
				n.draw_line(Vector2(x - 130 * d, y + 14), Vector2(x + 400 * d, y + 8), c, 13.0, true)
				n.draw_line(Vector2(x, y - 66), Vector2(x + 330 * d, y + 8), c, 3.5, true)
				n.draw_line(Vector2(x, y - 66), Vector2(x - 120 * d, y + 14), c, 3.5, true)
				n.draw_line(Vector2(x, y - 66), Vector2(x, y + 10), c, 9.0)
				n.draw_rect(Rect2(x - 130 * d - 22, y + 14, 44, 44), c)
				n.draw_rect(Rect2(x - 20 + 26 * d, y + 16, 34, 36), c)
				n.draw_line(Vector2(x + 300 * d, y + 10), Vector2(x + 300 * d, y + 190), c, 3.0, true)
				n.draw_rect(Rect2(x + 300 * d - 26, y + 190, 52, 20), c)
		"crepuscule":
			_hill(n, [820, 760, 700, 800, 690, 740, 800], c)
			n.draw_colored_polygon([Vector2(1372, 780), Vector2(1396, 500), Vector2(1468, 500), Vector2(1496, 780)], c)
			n.draw_colored_polygon([Vector2(1386, 504), Vector2(1420, 446), Vector2(1450, 448), Vector2(1480, 504)], dark)
			n.draw_rect(Rect2(1418, 590, 24, 34), _theme["light"])
			n.draw_rect(Rect2(1414, 716, 34, 64), dark)
		"bonbon":
			# Carrelage de salle de bain et canard.
			for y in range(-60, 1080, 128):
				n.draw_line(Vector2(-200, y), Vector2(2120, y + 6), Color(c, 0.7), 5.0)
			for x in range(-120, 2100, 128):
				n.draw_line(Vector2(x, -200), Vector2(x + 5, 1100), Color(c, 0.7), 5.0)
			var d := Vector2(1450, 690)
			var body := PackedVector2Array([d + Vector2(-250, -40), d + Vector2(-190, 10), d + Vector2(-90, -20), d + Vector2(10, -40), d + Vector2(20, -100),
					d + Vector2(0, -170), d + Vector2(40, -240), d + Vector2(120, -262), d + Vector2(190, -225), d + Vector2(212, -160), d + Vector2(190, -90),
					d + Vector2(225, 0), d + Vector2(215, 110), d + Vector2(150, 230), d + Vector2(-170, 230), d + Vector2(-240, 110)])
			n.draw_colored_polygon(body, c)
			n.draw_colored_polygon([d + Vector2(204, -190), d + Vector2(290, -168), d + Vector2(284, -140), d + Vector2(200, -132)], _theme["near"])
			n.draw_circle(d + Vector2(138, -190), 13, _theme["near"])
			Ink.stroke(n, d + Vector2(-130, 60), d + Vector2(60, 90), 26, _theme["near"])
		"foret":
			_hill(n, [560, 480, 560, 460, 540, 500, 560], c)
			for x: float in [40.0, 210.0, 330.0, 590.0, 700.0, 980.0, 1130.0, 1330.0, 1540.0, 1610.0, 1840.0]:
				var w := 22.0 + fmod(x, 17.0)
				n.draw_colored_polygon([Vector2(x - w, 1100), Vector2(x - w * 0.6, -200), Vector2(x + w * 0.5, -200), Vector2(x + w * 1.1, 1100)], dark)
				Ink.stroke(n, Vector2(x, 260 + fmod(x, 90.0)), Vector2(x + 70, 180 + fmod(x, 90.0)), 13, dark)
		"temple":
			_ground(n, [820, 800, 830, 810, 820], c)
			n.draw_colored_polygon([Vector2(560, 330), Vector2(960, 196), Vector2(1370, 336)], c)
			n.draw_rect(Rect2(590, 344, 750, 44), c)
			for i in 6:
				var x := 622.0 + i * 132.0
				var top: float = [388, 388, 540, 388, 388, 388][i]
				n.draw_rect(Rect2(x, top, 58, 460), c)
				for k in 2:
					n.draw_line(Vector2(x + 19 + k * 20, top + 26), Vector2(x + 19 + k * 20, 810), dark, 4.0)
			n.draw_colored_polygon([Vector2(880, 800), Vector2(900, 752), Vector2(1000, 768), Vector2(990, 812)], dark)
		"volcan":
			_ground(n, [930, 900, 850, 800, 690, 560, 400, 270, 250, 292, 260, 300, 430, 600, 730, 820, 880, 920], c)
			for i in 3:
				var p := Vector2(1010 + i * 70, 190 - i * 74)
				n.draw_colored_polygon(Ink.blot(p, 58.0 + i * 24.0, i, 16), dark)
			n.draw_colored_polygon([Vector2(868, 262), Vector2(930, 286), Vector2(1000, 268), Vector2(992, 420), Vector2(966, 380), Vector2(948, 560), Vector2(918, 410), Vector2(896, 440)], _theme["water"])
		"banquise":
			_ground(n, [800, 770, 700, 560, 420, 450, 380, 520, 610, 590, 700, 790, 760, 640, 660, 780, 810], c)
			_marks(n, Rect2(420, 520, 460, 220), 12, _theme["near"], Vector2(24, 40))
			# Un chalutier pris dans les glaces.
			var b := Vector2(1370, 770)
			n.draw_colored_polygon([b + Vector2(-130, -44), b + Vector2(150, -70), b + Vector2(110, 30), b + Vector2(-100, 30)], Color("a2493f"))
			n.draw_rect(Rect2(b + Vector2(-70, -112), Vector2(84, 62)), _theme["light"])
			n.draw_rect(Rect2(b + Vector2(-56, -98), Vector2(20, 18)), _theme["near"])
			n.draw_line(b + Vector2(50, -56), b + Vector2(56, -190), Color("4d3b3b"), 7.0, true)
			n.draw_line(b + Vector2(56, -186), b + Vector2(140, -68), Color("4d3b3b"), 3.0, true)
		"espace":
			_hill(n, [900, 860, 890, 830, 880, 850, 900], c)
			var p := Vector2(420, 800)
			n.draw_line(p, p + Vector2(20, -160), c, 16.0, true)
			var dish := PackedVector2Array()
			for i in 13:
				dish.append(p + Vector2(20, -170) + (Vector2.from_angle(PI * i / 12.0) * Vector2(120, 62)).rotated(-0.5))
			n.draw_colored_polygon(dish, c)
			n.draw_line(p + Vector2(20, -170), p + Vector2(-30, -262), c, 7.0, true)
		"neon":
			var x := -140.0
			for i in 15:
				var w: float = [130, 90, 170, 110, 80, 150][i % 6]
				var top: float = [470, 330, 560, 400, 620, 280, 510][i % 7]
				n.draw_rect(Rect2(x, top, w, 900), c)
				if i % 4 == 1:
					# Château d'eau sur le toit.
					for leg: float in [22.0, 66.0]:
						n.draw_line(Vector2(x + leg, top), Vector2(x + leg, top - 40), c, 6.0)
					n.draw_rect(Rect2(x + 12, top - 96, 64, 60), c)
					n.draw_colored_polygon([Vector2(x + 4, top - 94), Vector2(x + 44, top - 126), Vector2(x + 84, top - 94)], c)
				for k in 3:
					if (i + k) % 3 == 0:
						n.draw_rect(Rect2(x + 22 + k * 24, top + 50 + k * 70, 18, 26), _theme["light"])
				x += w + 6.0


func _draw_near() -> void:
	var c: Color = _theme["near"]
	var n := _near
	var dark := c.darkened(0.14)
	match _name:
		"prairie":
			_hill(n, [880, 800, 860, 900, 810, 870, 830], c)
			_marks(n, Rect2(0, 900, 1900, 130), 30, dark, Vector2(8, -22))
			for p: Vector2 in [Vector2(240, 826), Vector2(296, 836), Vector2(1330, 838)]:
				n.draw_line(p, p + Vector2(2, -60), dark, 8.0)
				n.draw_colored_polygon(Ink.blot(p + Vector2(2, -84), 38, int(p.x), 14), dark)
		"couchant":
			_ground(n, [900, 900, 850, 850, 880, 880, 940, 940, 870, 870, 910, 910, 830, 830, 900, 900], c)
			_marks(n, Rect2(0, 950, 1900, 90), 22, dark, Vector2(30, 0))
		"crepuscule":
			_hill(n, [900, 930, 850, 880, 940, 860, 900], c)
			_marks(n, Rect2(0, 940, 1900, 90), 26, dark, Vector2(6, -20))
		"bonbon":
			# Bord de la baignoire.
			_hill(n, [905, 900, 896, 896, 900, 905], c)
			n.draw_rect(Rect2(-250, 930, 2420, 400), dark)
		"foret":
			_hill(n, [860, 800, 850, 780, 840, 810, 870], c)
			for i in 16:
				var p := Vector2(-20 + i * 128, 830 + (i * 37) % 60)
				for k in 5:
					Ink.stroke(n, p, p + Vector2.from_angle(-PI / 2 + (k - 2) * 0.42) * (54.0 + k % 2 * 16.0), 10, dark)
		"temple":
			_ground(n, [900, 880, 910, 890, 870, 900, 880, 910], c)
			for p: Vector2 in [Vector2(190, 890), Vector2(1700, 880)]:
				n.draw_line(p, p + Vector2(6, -180), c, 16.0)
				n.draw_colored_polygon([p + Vector2(-34, -96), p + Vector2(-42, -370), p + Vector2(6, -470), p + Vector2(48, -350), p + Vector2(42, -100)], c)
		"volcan":
			_ground(n, [860, 900, 820, 930, 870, 950, 900, 960, 880, 930, 840, 910, 800, 870], c)
		"banquise":
			_ground(n, [900, 870, 910, 850, 930, 900, 880, 940, 890, 860, 920], c)
			_marks(n, Rect2(0, 930, 1900, 90), 20, dark, Vector2(44, 6))
		"espace":
			_hill(n, [950, 930, 960, 910, 950, 920, 960], c)
			for p: Vector2 in [Vector2(300, 990), Vector2(860, 970), Vector2(1240, 1000), Vector2(1660, 980)]:
				n.draw_set_transform(p, 0.0, Vector2(1, 0.28))
				n.draw_colored_polygon(Ink.blot(Vector2.ZERO, 62.0 + fmod(p.x, 40.0), int(p.x)), dark)
			n.draw_set_transform(Vector2.ZERO)
		"neon":
			_ground(n, [820, 820, 760, 760, 860, 860, 800, 800, 730, 730, 880, 880, 810, 810, 850, 850, 770, 770], c)


## Ailes du moulin.
func _draw_wheel() -> void:
	var c: Color = _theme["light"]
	for i in 4:
		_wheel.draw_set_transform(Vector2.ZERO, i * PI / 2 + 0.3)
		_wheel.draw_line(Vector2.ZERO, Vector2(178, 0), c, 7.0, true)
		for k in 6:
			_wheel.draw_line(Vector2(46 + k * 25, 0), Vector2(46 + k * 25, 34), c, 4.0)
		_wheel.draw_line(Vector2(46, 34), Vector2(174, 34), c, 4.0)
	_wheel.draw_set_transform(Vector2.ZERO)


func _draw_air() -> void:
	for m in _motes:
		var p: Vector2 = m["pos"]
		var s: float = m["size"]
		match _theme["air"]:
			"neige": _air.draw_circle(p, 5.0 * s, Color("ffffff"))
			"braises": _air.draw_circle(p, 3.6 * s, _theme["water"])
			"feuilles":
				var d := Vector2.from_angle(_clock * 1.4 + m["phase"]) * 13.0 * s
				Ink.stroke(_air, p - d, p + d, 4.0 + 8.0 * absf(sin(_clock * 2.0 + m["phase"])), _theme["grass"])
