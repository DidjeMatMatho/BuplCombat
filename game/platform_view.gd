extends Node2D
## Une plateforme et ce qui pousse dessus. Dessinée une fois, puis seulement déplacée.

const Abilities = preload("res://game/abilities.gd")
const Icons = preload("res://ui/icons.gd")
const Ink = preload("res://ui/ink.gd")

var theme := {}
var half := 0.0
var tall := 0.0
var radius := 0.0
var flags := 0
var _clock := 0.0
var _id := 0
var _size := 0.0               ## Taille pour laquelle le décor a été choisi.
var _items: Array[Vector3] = []
var _scars: Array[Vector3] = []
var _cap: Array[Vector2] = []  ## Couche du dessus : [position sur le contour, épaisseur].


func setup(id: int, state: Dictionary, palette: Dictionary) -> void:
	theme = palette
	_id = id
	_items.clear()
	_scars.clear()
	_cap.clear()
	show_behind_parent = true
	var rng := RandomNumberGenerator.new()
	rng.seed = id * 7919 + int(palette["sky"].to_rgba32())
	var h: float = state["half"]
	var v: float = state["tall"]
	var r: float = state["radius"]
	var length := (h + v) * 4.0 + TAU * r
	_size = length
	for i in mini(int(length / 230.0) + 1, 30):
		var t := rng.randf()
		var n: Vector2 = _rim(h, v, r, t)[1]
		if n.rotated(state["angle"]).y < -0.6:
			_items.append(Vector3(t, rng.randf_range(0.8, 1.3), rng.randf()))
	for i in mini(int((h + r) * (1.0 + v / 40.0) / 34.0), 60):
		_scars.append(Vector3(rng.randf_range(-0.92, 0.92), rng.randf_range(-0.1, 0.66), rng.randf_range(0.6, 1.3)))
	# Le dessus est peint une fois pour toutes : il tourne ensuite avec la plateforme.
	var steps := clampi(int(length / 15.0), 12, 300)
	for i in steps:
		var t := fposmod(0.5 + float(i) / steps, 1.0)
		var n: Vector2 = _rim(h, v, r, t)[1]
		if n.rotated(state["angle"]).y < -0.25:
			_cap.append(Vector2(t, minf(r + v * 0.4, 60.0) * rng.randf_range(0.26, 0.5)))


func update(state: Dictionary, at: Vector2, delta: float) -> void:
	_clock += delta
	position = at
	rotation = state["angle"]
	# Tant qu'elle pousse, c'est le joueur qu'on voit (voir view.gd).
	visible = not state["flags"] & 8
	if not visible:
		flags = state["flags"]
		return
	if state["flags"] & 2:
		position += Vector2(randf_range(-4, 4), randf_range(-4, 4))
	var resized: bool = absf(state["half"] - half) > 0.3 or absf(state["tall"] - tall) > 0.3 or absf(state["radius"] - radius) > 0.3 or state["flags"] != flags
	if not resized and not flags & 4:
		return
	half = state["half"]
	tall = state["tall"]
	radius = state["radius"]
	var length := (half + tall) * 4.0 + TAU * radius
	if length > _size * 1.5 or flags & 8:
		setup(_id, state, theme)
	flags = state["flags"]
	queue_redraw()


## Contour d'un rectangle arrondi : demi-longueur h, demi-hauteur v (nulle : capsule), rayon r.
static func outline(h: float, v: float, r: float) -> PackedVector2Array:
	# Une bulle a une longueur nulle : on évite les points confondus.
	h = maxf(h, 0.6)
	var pts := PackedVector2Array()
	var corners: Array[Vector2] = [Vector2(h, -v), Vector2(h, v), Vector2(-h, v), Vector2(-h, -v)]
	var bend := clampi(int(r / 14.0), 7, 36)
	for i in 4:
		for j in bend + 1:
			var at := corners[i] + Vector2.from_angle((i - 1 + float(j) / bend) * PI / 2) * r
			if pts.is_empty() or not at.is_equal_approx(pts[-1]):
				pts.append(at)
		# Des points le long des côtés droits, pour que le trait y soit irrégulier aussi.
		var from := pts[-1]
		var to := corners[(i + 1) % 4] + Vector2.from_angle(i * PI / 2) * r
		var cuts := mini(int(from.distance_to(to) / 18.0), 60)
		for k in range(1, cuts):
			pts.append(from.lerp(to, float(k) / cuts))
	return pts


## Point du contour : t de 0 à 1 en partant du dessus à gauche. Renvoie [position, normale].
func _rim(h: float, v: float, r: float, t: float) -> Array[Vector2]:
	var bend := PI / 2 * r
	var d := fposmod(t, 1.0) * (4.0 * (h + v) + 4.0 * bend)
	var corners: Array[Vector2] = [Vector2(h, -v), Vector2(h, v), Vector2(-h, v), Vector2(-h, -v)]
	for i in 4:
		var side := (h if i % 2 == 0 else v) * 2.0
		var out := Vector2.from_angle((i - 1) * PI / 2)
		if d < side:
			return [corners[i] + out * r - out.rotated(PI / 2) * (side - d), out]
		d -= side
		if d < bend:
			var n := out.rotated(d / r)
			return [corners[i] + n * r, n]
		d -= bend
	return [corners[3] + Vector2.UP * r, Vector2.UP]


func _draw() -> void:
	var r := radius
	if flags & 4:
		# Éclipsée : seul le contour rappelle qu'elle va revenir.
		var ghost := outline(half, tall, r)
		for i in range(0, ghost.size(), 2):
			draw_line(ghost[i], ghost[(i + 1) % ghost.size()], Color(Icons.TINTS[Abilities.BLINK_GUN], 0.4 + 0.2 * sin(_clock * 4.0)), 3.0, true)
		return
	var grass: Color = theme["grass"]
	var earth: Color = theme["earth"]
	if flags & 1:
		grass = grass.lerp(Color("9cc08a"), 0.7)
		earth = earth.lerp(Color("4c8650"), 0.6)
	Ink.shape(self, outline(half, tall, r), earth, 4.5)
	if _cap.size() > 2:
		# Bande de triangles : reste valable même quand la plateforme rétrécit.
		var top := PackedVector2Array()
		var order := PackedInt32Array()
		for i in _cap.size():
			var at := _rim(half, tall, r, _cap[i].x)
			var edge := 0.12 if i in [0, _cap.size() - 1] else 1.0
			top.append(at[0])
			top.append(at[0] - at[1] * minf(_cap[i].y, (r + tall) * 0.6) * edge)
			if i > 0:
				order.append_array([i * 2 - 2, i * 2 - 1, i * 2, i * 2 - 1, i * 2 + 1, i * 2])
		RenderingServer.canvas_item_add_triangle_array(get_canvas_item(), order, top, [grass])
	if Settings.quality() == 0:
		return
	for s in _scars:
		var at := Vector2(s.x * half, s.y * (r + tall))
		Ink.stroke(self, at, at + Vector2(20, -7) * s.z, 5.0, earth.lightened(0.13))
	for t in _items:
		var at := _rim(half, tall, r, t.x)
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
