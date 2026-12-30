extends Node2D
## Éclats, ondes et explosions, dessinés par poses franches : rien ne s'efface en fondu.

const Ink = preload("res://ui/ink.gd")
const Style = preload("res://ui/style.gd")
const MAX := [70, 160, 260]
const POSES := 24.0             ## Images par seconde des effets.

var time_scale := 1.0
var _particles: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _bolts: Array[Dictionary] = []
var _texts: Array[Dictionary] = []
var _booms: Array[Dictionary] = []
var _wait := 0.0


func clear() -> void:
	_particles.clear()
	_rings.clear()
	_bolts.clear()
	_texts.clear()
	_booms.clear()


## shape : 0 rond, 1 étincelle étirée, 2 éclat qui tourne, 3 fumée qui grossit.
func burst(pos: Vector2, count: int, color: Color, speed: float, size: float, options := {}) -> void:
	var q: int = Settings.quality()
	count = maxi(1, roundi(count * [0.35, 0.7, 1.0][q]))
	var bias: Vector2 = options.get("bias", Vector2.ZERO)
	var life: float = options.get("life", 0.6)
	var spread: float = options.get("spread", TAU)
	var angle: float = options.get("angle", 0.0)
	for i in count:
		if _particles.size() >= MAX[q]:
			return
		var t := life * randf_range(0.5, 1.4)
		_particles.append({
			"pos": pos + Vector2.from_angle(randf() * TAU) * randf() * float(options.get("area", 0.0)),
			"vel": Vector2.from_angle(angle + randf_range(-0.5, 0.5) * spread) * randf_range(0.2, 1.0) * speed + bias,
			"life": t, "max": t, "color": color.lerp(options.get("color2", color), randf()),
			"size": size * randf_range(0.5, 1.2), "gravity": options.get("gravity", 700.0),
			"drag": options.get("drag", 1.0), "shape": options.get("shape", 0), "spin": randf_range(-9, 9), "rot": randf() * TAU,
		})


func ring(pos: Vector2, radius: float, color: Color, life: float, width := 7.0, inward := false) -> void:
	_rings.append({"pos": pos, "radius": radius, "color": color, "life": life, "max": life, "width": width, "in": inward})


func boom(pos: Vector2, radius: float) -> void:
	_booms.append({"pos": pos, "radius": radius, "life": 0.55, "max": 0.55, "rot": randf() * TAU})


func bolt(points: Array, color: Color, life: float, width := 6.0) -> void:
	_bolts.append({"points": points, "color": color, "life": life, "max": life, "width": width})


func text(pos: Vector2, what: String, color: Color, size := 26, life := 1.1) -> void:
	_texts.append({"pos": pos, "text": what, "color": color, "size": size, "life": life, "max": life})


func _process(delta: float) -> void:
	delta *= time_scale
	for p in _particles:
		p["life"] -= delta
		p["vel"] = p["vel"] * exp(-float(p["drag"]) * delta) + Vector2(0, p["gravity"]) * delta
		p["pos"] += p["vel"] * delta
		p["rot"] += p["spin"] * delta
	_particles = _particles.filter(_alive)
	for list: Array in [_rings, _bolts, _texts, _booms]:
		for o: Dictionary in list:
			o["life"] -= delta
	_rings = _rings.filter(_alive)
	_bolts = _bolts.filter(_alive)
	_texts = _texts.filter(_alive)
	_booms = _booms.filter(_alive)
	for t in _texts:
		t["pos"] += Vector2(0, -42) * delta
	_wait -= delta
	if _wait <= 0.0:
		_wait = 1.0 / POSES
		queue_redraw()


func _alive(o: Dictionary) -> bool:
	return o["life"] > 0.0


func _draw() -> void:
	for b in _booms:
		_draw_boom(b)
	for r in _rings:
		# Une onde, c'est une couronne de coups de pinceau.
		var t: float = 1.0 - r["life"] / r["max"]
		var far := 1.0 - pow(1.0 - t, 3.0)
		var radius: float = maxf(4.0, r["radius"] * ((1.0 - far) if r["in"] else far))
		var count := clampi(int(radius / 11.0), 7, 22)
		for i in count:
			var a := i * TAU / count + sin(i * 5.0) * 0.12
			var length := (0.5 + 0.35 * sin(i * 3.7)) * TAU / count
			var here := Vector2.from_angle(a) * radius
			Ink.stroke(self, r["pos"] + here, r["pos"] + here.rotated(length), (r["width"] + 3.0) * (1.0 - t * 0.8), r["color"])
	for b in _bolts:
		var t: float = b["life"] / b["max"]
		var pts := PackedVector2Array(b["points"])
		draw_polyline(pts, Ink.INK, b["width"] * t + 8.0, true)
		draw_polyline(pts, b["color"], b["width"] * t + 1.5, true)
	for p in _particles:
		var t: float = p["life"] / p["max"]
		var size: float = p["size"]
		match int(p["shape"]):
			0: draw_circle(p["pos"], maxf(0.5, size * minf(1.0, t * 1.8)), p["color"])
			1:
				var v: Vector2 = p["vel"]
				Ink.stroke(self, p["pos"], p["pos"] - v * 0.05, maxf(2.0, size * 1.4 * t), p["color"])
			2:
				var a := Vector2.from_angle(p["rot"]) * size * minf(1.0, t * 2.0)
				if a.length() > 0.6:
					draw_colored_polygon([p["pos"] + a, p["pos"] + a.rotated(2.2) * 0.8, p["pos"] + a.rotated(4.1) * 0.9], p["color"])
			3:
				var puff := size * sin(PI * minf(1.0, t * 0.9 + 0.1))
				if puff > 1.0:
					draw_colored_polygon(Ink.blot(p["pos"], puff, int(p["rot"] * 10.0), 11), p["color"])
	var font := Style.BOLD
	for o in _texts:
		var at: Vector2 = o["pos"] - Vector2(200, 0)
		draw_string_outline(font, at, o["text"], HORIZONTAL_ALIGNMENT_CENTER, 400, o["size"], 10, Ink.INK)
		draw_string(font, at, o["text"], HORIZONTAL_ALIGNMENT_CENTER, 400, o["size"], o["color"])


## Trois poses : l'éclair, la boule, puis des bouffées qui se dispersent.
func _draw_boom(b: Dictionary) -> void:
	var t: float = 1.0 - b["life"] / b["max"]
	var c: Vector2 = b["pos"]
	var r: float = b["radius"]
	if t < 0.14:
		Ink.shape(self, _star(c, r * 1.05, b["rot"], 9), Ink.PAPER, 6.0)
	elif t < 0.42:
		Ink.shape(self, _star(c, r * (0.92 + t * 0.3), b["rot"] + 0.4, 11), Color("e0632f"), 6.0)
		draw_colored_polygon(_star(c, r * (0.75 - t * 0.7), b["rot"], 8), Color("f0c04a"))
	else:
		for i in 7:
			var out := Vector2.from_angle(b["rot"] + i * TAU / 7.0) * r * (0.45 + t * 0.5 + 0.12 * sin(i * 4.0))
			var size := r * 0.34 * (1.0 - (t - 0.42) / 0.6)
			if size > 2.0:
				Ink.shape(self, Ink.blot(c + out, size, i, 12), Color("d9ccb0") if i % 3 else Color("a89a84"), 3.5)


func _star(c: Vector2, r: float, turn: float, points: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in points * 2:
		var far := (1.0 + 0.14 * sin(i * 2.3)) if i % 2 == 0 else 0.66 + 0.07 * sin(i * 1.7)
		pts.append(c + Vector2.from_angle(turn + i * PI / points) * r * far)
	return pts
