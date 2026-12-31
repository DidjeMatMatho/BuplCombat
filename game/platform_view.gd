extends Node2D
## Une plateforme et ce qui pousse dessus. Dessinée une fois, puis seulement déplacée.

const Abilities = preload("res://game/abilities.gd")
const Icons = preload("res://ui/icons.gd")
const Ink = preload("res://ui/ink.gd")

var theme := {}
var half := 0.0
var radius := 0.0
var flags := 0
var _clock := 0.0
var _items: Array[Vector3] = []
var _scars: Array[Vector3] = []
var _cap: Array[Vector2] = []  ## Couche du dessus : [position sur le contour, épaisseur].


func setup(id: int, state: Dictionary, palette: Dictionary) -> void:
	theme = palette
	show_behind_parent = true
	var rng := RandomNumberGenerator.new()
	rng.seed = id * 7919 + int(palette["sky"].to_rgba32())
	var h: float = state["half"]
	var r: float = state["radius"]
	var length := (h * 2.0 + PI * r) * 2.0
	for i in int(length / 230.0) + 1:
		var t := rng.randf()
		var n: Vector2 = _rim(h, r, t)[1]
		if n.rotated(state["angle"]).y < -0.6:
			_items.append(Vector3(t, rng.randf_range(0.8, 1.3), rng.randf()))
	for i in int((h + r) / 34.0):
		_scars.append(Vector3(rng.randf_range(-0.92, 0.92), rng.randf_range(-0.1, 0.66), rng.randf_range(0.6, 1.3)))
	# Le dessus est peint une fois pour toutes : il tourne ensuite avec la plateforme.
	var steps := int(length / 15.0)
	for i in steps:
		var t := fposmod(0.5 + float(i) / steps, 1.0)
		var n: Vector2 = _rim(h, r, t)[1]
		if n.rotated(state["angle"]).y < -0.25:
			_cap.append(Vector2(t, r * rng.randf_range(0.26, 0.5)))


func update(state: Dictionary, at: Vector2, delta: float) -> void:
	_clock += delta
	position = at
	rotation = state["angle"]
	if state["flags"] & 2:
		position += Vector2(randf_range(-4, 4), randf_range(-4, 4))
	var resized: bool = absf(state["half"] - half) > 0.3 or absf(state["radius"] - radius) > 0.3 or state["flags"] != flags
	if not resized and not flags & 4:
		return
	half = state["half"]
	radius = state["radius"]
	flags = state["flags"]
	queue_redraw()



static func _capsule(h: float, r: float) -> PackedVector2Array:
	# Une bulle a une longueur nulle : on évite les points confondus.
	h = maxf(h, 0.6)
	var pts := PackedVector2Array()
	for side: float in [1.0, -1.0]:
		for i in 15:
			var a := -PI / 2 + PI * i / 14.0 + (0.0 if side > 0 else PI)
			pts.append(Vector2(h * side, 0) + Vector2.from_angle(a) * r)
		# Des points le long des côtés droits, pour que le trait y soit irrégulier aussi.
		var cuts := int(h * 2.0 / 18.0)
		for i in range(1, cuts):
			pts.append(Vector2(h - h * 2.0 * i / cuts, r) * side)
	return pts


## Point du contour : t de 0 à 1 en partant du dessus à gauche.
func _rim(half: float, radius: float, t: float) -> Array[Vector2]:
	var flat := half * 2.0
	var bend := PI * radius
	var d := fposmod(t, 1.0) * (flat + bend) * 2.0
	if d < flat:
		return [Vector2(-half + d, -radius), Vector2.UP]
	d -= flat
	if d < bend:
		var n := Vector2.from_angle(-PI / 2 + d / radius)
		return [Vector2(half, 0) + n * radius, n]
	d -= bend
	if d < flat:
		return [Vector2(half - d, radius), Vector2.DOWN]
	var n := Vector2.from_angle(PI / 2 + (d - flat) / radius)
	return [Vector2(-half, 0) + n * radius, n]


func _draw() -> void:
	var r := radius
	if flags & 4:
		# Éclipsée : seul le contour rappelle qu'elle va revenir.
		var ghost := _capsule(half, r)
		for i in range(0, ghost.size(), 2):
			draw_line(ghost[i], ghost[(i + 1) % ghost.size()], Color(Icons.TINTS[Abilities.BLINK_GUN], 0.4 + 0.2 * sin(_clock * 4.0)), 3.0, true)
		return
	var grass: Color = theme["grass"]
	var earth: Color = theme["earth"]
	if flags & 1:
		grass = grass.lerp(Color("9cc08a"), 0.7)
		earth = earth.lerp(Color("4c8650"), 0.6)
	Ink.shape(self, _capsule(half, r), earth, 4.5)
	if _cap.size() > 2:
		# Bande de triangles : reste valable même quand la plateforme rétrécit.
		var top := PackedVector2Array()
		var order := PackedInt32Array()
		for i in _cap.size():
			var at := _rim(half, r, _cap[i].x)
			var edge := 0.12 if i in [0, _cap.size() - 1] else 1.0
			top.append(at[0])
			top.append(at[0] - at[1] * minf(_cap[i].y, r * 0.6) * edge)
			if i > 0:
				order.append_array([i * 2 - 2, i * 2 - 1, i * 2, i * 2 - 1, i * 2 + 1, i * 2])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), order, top, [grass])
	if Settings.quality() == 0:
		return
	for s in _scars:
		var at := Vector2(s.x * half, s.y * r)
		Ink.stroke(self, at, at + Vector2(20, -7) * s.z, 5.0, earth.lightened(0.13))
	for t in _items:
		var at := _rim(half, r, t.x)
		_draw_decor(theme["decor"], at[0], at[1], t.y, t.z)


func _draw_decor(kind: String, at: Vector2, up: Vector2, s: float, pick: float) -> void:
	var side := up.orthogonal()
	var stem := up.rotated((pick - 0.5) * 0.5)
	match kind:
		"fleurs":
			var top := at + stem * 19.0 * s
			draw_line(at, top, Ink.INK, 3.0, true)
			Ink.shape(self, Ink.blot(top, 5.5 * s, int(pick * 90), 9), Color("f7f1e1") if pick > 0.4 else Color("d2453b"), 2.0)
		"herbes":
			for i in 3:
				Ink.stroke(self, at + side * (i - 1) * 5.0, at + stem.rotated((i - 1) * 0.35) * (20.0 + i % 2 * 12.0) * s, 5.0, Ink.INK)
		"champignons":
			var top := at + stem * 13.0 * s
			draw_line(at, top, Ink.INK, 9.0 * s)
			draw_line(at, top, Ink.PAPER, 5.0 * s)
			var cap := PackedVector2Array()
			for i in 9:
				cap.append(top + side.rotated(PI * i / 8.0) * (13.0 + (i % 3)) * s)
			Ink.shape(self, cap, Color("b8453b") if pick > 0.5 else Color("e3d3a8"), 2.5)
		"antennes":
			var top := at + up * 44.0 * s
			draw_line(at, top, Ink.INK, 4.0, true)
			for i in 3:
				draw_line(top - side * (15.0 - i * 3.0) * s - up * i * 9.0, top + side * (15.0 - i * 3.0) * s - up * i * 9.0, Ink.INK, 3.0, true)
