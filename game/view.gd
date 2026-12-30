extends Node2D
## Affiche les instantanés reçus de l'hôte. Ne contient aucune règle du jeu.

const Abilities = preload("res://game/abilities.gd")
const Icons = preload("res://ui/icons.gd")
const Maps = preload("res://game/maps.gd")
const Sfx = preload("res://game/sfx.gd")
const Sim = preload("res://game/sim.gd")
const Snapshot = preload("res://game/snapshot.gd")

const SIZE := Sim.WORLD
const SLOT_KEYS: Array[String] = ["Clic G", "Clic D", "E"]
const SLOT_PADS: Array[String] = ["X", "B", "RB"]

var using_pad := false
var aim := 0.0

var _state := {}
var _shown := {}                ## Positions lissées : clé -> Vector2
var _speed := {}                ## Vitesses affichées des joueurs, pour l'étirement.
var _particles: Array[Dictionary] = []
var _rings: Array[Dictionary] = []
var _shake := 0.0
var _clock := 0.0
var _sfx: Sfx
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	_sfx = Sfx.new()
	add_child(_sfx)
	Net.snapshot_received.connect(_on_snapshot)
	Net.events_received.connect(_on_events)


func reset() -> void:
	_state = {}
	_shown.clear()
	_speed.clear()
	_particles.clear()
	_rings.clear()
	_shake = 0.0


func my_position() -> Vector2:
	return _shown.get("p%d" % Net.my_id(), SIZE / 2)


func _on_snapshot(bytes: PackedByteArray) -> void:
	_state = Snapshot.decode(bytes)


func _process(delta: float) -> void:
	_clock += delta
	if not _state.is_empty():
		var weight := 1.0 - exp(-45.0 * delta)
		var keep := {}
		for group: Array in [["p", "players"], ["l", "platforms"], ["e", "entities"]]:
			for o: Dictionary in _state[group[1]]:
				var key: String = group[0] + str(o["id"])
				var old: Vector2 = _shown.get(key, o["pos"])
				# Au-delà, c'est une téléportation : pas de glissade.
				var now: Vector2 = o["pos"] if old.distance_to(o["pos"]) > 180.0 else old.lerp(o["pos"], weight)
				keep[key] = now
				if group[0] == "p" and delta > 0.0:
					var v: Vector2 = _speed.get(o["id"], Vector2.ZERO)
					_speed[o["id"]] = v.lerp((now - old) / delta, 0.25)
		_shown = keep
	for p in _particles:
		p["life"] -= delta
		p["vel"] += Vector2(0, p["gravity"]) * delta
		p["pos"] += p["vel"] * delta
	_particles = _particles.filter(func(p: Dictionary) -> bool: return p["life"] > 0.0)
	for r in _rings:
		r["life"] -= delta
	_rings = _rings.filter(func(r: Dictionary) -> bool: return r["life"] > 0.0)
	_shake = move_toward(_shake, 0.0, delta * 45.0)
	position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	queue_redraw()


# --- Effets ------------------------------------------------------------------

func _on_events(events: Array) -> void:
	for e: Array in events:
		var pos: Vector2 = e[1]
		_sfx.play(e[0])
		match e[0]:
			"explosion":
				_ring(pos, e[2], Color("ffb347"), 0.4)
				_burst(pos, 30, Color("ff9f1c"), 620.0, 9.0)
				_burst(pos, 14, Color("5a5a66"), 300.0, 14.0)
				_shake = maxf(_shake, 16.0)
			"death":
				_burst(pos, 34, _color(e[2]), 560.0, 10.0)
				_ring(pos, 90.0, _color(e[2]), 0.35)
				_shake = maxf(_shake, 9.0)
			"revive":
				_ring(pos, 110.0, Color("ffe066"), 0.6)
				_burst(pos, 20, Color("ffe066"), 300.0, 6.0)
			"gust":
				for i in 3:
					_ring(pos, Sim.GUST_RANGE * (1.0 - i * 0.22), Color("d8f8ff"), 0.45)
			"blink":
				_burst(pos, 14, Color("00d5ff"), 260.0, 6.0)
			"dash":
				_burst(pos, 10, _color(e[2]), 220.0, 7.0)
			"splash":
				_burst(pos, 24, Color("a9e4ff"), 520.0, 8.0, Vector2.UP * 260.0)
			"thud":
				_burst(pos, 12, Color("8d8d99"), 260.0, 6.0)
				_shake = maxf(_shake, 7.0)
			"resize":
				_ring(pos, 70.0, Icons.TINTS[Abilities.GROW if e[2] == Sim.Kind.GROW else Abilities.SHRINK], 0.35)
			"hit", "place":
				_burst(pos, 8, Color("e8c39e"), 180.0, 4.0)


func _burst(pos: Vector2, count: int, color: Color, speed: float, size: float, bias := Vector2.ZERO) -> void:
	for i in count:
		var life := randf_range(0.3, 0.8)
		_particles.append({
			"pos": pos, "vel": Vector2.from_angle(randf() * TAU) * randf_range(0.2, 1.0) * speed + bias,
			"life": life, "max": life, "color": color, "size": size * randf_range(0.5, 1.2), "gravity": 700.0,
		})


func _ring(pos: Vector2, radius: float, color: Color, life: float) -> void:
	_rings.append({"pos": pos, "radius": radius, "color": color, "life": life, "max": life})


func _color(id: int) -> Color:
	return Net.COLORS[Net.players[id]["color"]] if Net.players.has(id) else Color.GRAY


# --- Dessin ------------------------------------------------------------------

func _draw() -> void:
	_draw_sky()
	if _state.is_empty():
		_draw_water(Sim.WATER_START)
		return
	for pl: Dictionary in _state["platforms"]:
		_draw_platform(pl)
	for e: Dictionary in _state["entities"]:
		_draw_entity(e)
	for p: Dictionary in _state["players"]:
		if p["flags"] & Snapshot.ALIVE:
			_draw_player(p)
	for r in _rings:
		var t: float = 1.0 - r["life"] / r["max"]
		var radius: float = r["radius"] * (1.0 - pow(1.0 - t, 3.0))
		draw_circle(r["pos"], radius, Color(r["color"], 0.28 * (1.0 - t)))
		draw_arc(r["pos"], maxf(radius, 1.0), 0, TAU, 48, Color(r["color"], 1.0 - t), 7.0 * (1.0 - t) + 1.0, true)
	for p in _particles:
		draw_circle(p["pos"], maxf(0.5, p["size"] * p["life"] / p["max"]), p["color"])
	_draw_water(_state["water"])
	if Net.phase == Net.Phase.PLAYING:
		_draw_hud()


func _draw_sky() -> void:
	var base: Color = Maps.LIST[_state.get("map", 0)]["sky"]
	var top := base.darkened(0.35)
	var low := base.lightened(0.35)
	# Débordement de 40 px pour que la secousse ne montre pas les bords.
	draw_polygon([Vector2(-40, -40), Vector2(SIZE.x + 40, -40), SIZE + Vector2(40, 40), Vector2(-40, SIZE.y + 40)],
			[top, top, low, low])
	for i in 6:
		var x := fposmod(i * 370.0 + _clock * (6.0 + i * 2.0), SIZE.x + 500.0) - 250.0
		var y := 110.0 + (i * 137) % 420
		for j in 4:
			draw_circle(Vector2(x + j * 46.0, y + sin(j * 2.1 + i) * 14.0), 38.0 + (j % 2) * 16.0, Color(1, 1, 1, 0.13))


func _draw_water(level: float) -> void:
	for layer in 2:
		var pts := PackedVector2Array()
		for i in 49:
			var x := i * 42.0 - 45.0
			pts.append(Vector2(x, level + layer * 14.0 + sin(x * 0.012 + _clock * (1.8 + layer)) * 7.0))
		pts.append(Vector2(SIZE.x + 60, maxf(SIZE.y, level) + 60))
		pts.append(Vector2(-60, maxf(SIZE.y, level) + 60))
		draw_colored_polygon(pts, Color("2a6fbb", 0.5 if layer == 0 else 0.75))


func _capsule(center: Vector2, angle: float, half: float, radius: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var dir := Vector2.from_angle(angle)
	for side: float in [1.0, -1.0]:
		for i in 15:
			var a := angle - PI / 2 + PI * i / 14.0 + (0.0 if side > 0 else PI)
			pts.append(center + dir * half * side + Vector2.from_angle(a) * radius)
	return pts


func _draw_platform(pl: Dictionary) -> void:
	var c: Vector2 = _shown.get("l%d" % pl["id"], pl["pos"])
	var alpha := 1.0
	var grass := Color("6cc24a")
	var earth := Color("8a5a3c")
	if pl["life"] < 255:
		grass = Color("63e6be")
		earth = Color("2f9e85")
		if pl["life"] < 40:
			alpha = 0.55 + 0.4 * sin(_clock * 18.0)
	draw_colored_polygon(_capsule(c, pl["angle"], pl["half"], pl["radius"]), Color(grass, alpha))
	draw_colored_polygon(_capsule(c, pl["angle"], pl["half"], maxf(3.0, pl["radius"] - 9.0)), Color(earth, alpha))
	draw_colored_polygon(_capsule(c, pl["angle"], pl["half"] * 0.92, maxf(1.5, pl["radius"] * 0.45)),
			Color(earth.lightened(0.12), alpha))


func _draw_player(p: Dictionary) -> void:
	var id: int = p["id"]
	var mine := id == Net.my_id()
	var flags: int = p["flags"]
	var alpha := 1.0
	if flags & Snapshot.INVISIBLE:
		if not mine:
			return
		alpha = 0.35
	var c: Vector2 = _shown.get("p%d" % id, p["pos"])
	var r: float = Sim.PLAYER_RADIUS * p["scale"]
	var color := _color(id)
	var look := Vector2.from_angle(aim if mine else p["aim"])

	if flags & Snapshot.ROCK:
		var pts := PackedVector2Array()
		for i in 9:
			pts.append(c + Vector2.from_angle(i * TAU / 9.0 + c.x * 0.03) * r * (1.12 if i % 2 else 0.95))
		draw_colored_polygon(pts, Color("7d7d8a"))
		draw_circle(c, r * 0.55, color.darkened(0.2), true, -1.0, true)
	else:
		_draw_slime(p, c, r, color, look, alpha)
	if flags & Snapshot.DASH:
		var back: Vector2 = -(_speed.get(id, Vector2.ZERO) as Vector2).normalized()
		for i in 4:
			draw_circle(c + back * r * (i + 1) * 0.8, r * (0.8 - i * 0.15), Color(color, 0.35 - i * 0.07))
	if flags & Snapshot.SHIELD:
		draw_arc(c, r + 9.0, 0, TAU, 32, Color(1, 1, 1, 0.5 + 0.3 * sin(_clock * 12.0)), 3.0, true)

	var who: String = Net.players[id]["name"] if Net.players.has(id) else ""
	_text(who, c + Vector2(0, -r - 16.0), 20, Color(color.lightened(0.55), alpha))
	if mine:
		for i in 6:
			draw_circle(c + look * (r + 22.0 + i * 15.0), 3.6 - i * 0.4, Color(1, 1, 1, 0.75 - i * 0.1))


func _draw_slime(p: Dictionary, c: Vector2, r: float, color: Color, look: Vector2, alpha: float) -> void:
	var up := Vector2.from_angle(p["normal"])
	var right := Vector2(-up.y, up.x)
	var grounded: bool = p["flags"] & Snapshot.GROUNDED != 0
	var wide := 1.08
	var tall := 1.0
	if grounded:
		var rate := 16.0 if p["flags"] & Snapshot.WALKING else 4.0
		wide += sin(_clock * rate + p["id"]) * 0.06
		tall = 2.0 - wide
	else:
		var v: Vector2 = _speed.get(p["id"], Vector2.ZERO)
		var stretch := clampf(v.length() / 3200.0, 0.0, 0.28)
		if v.length() > 60.0:
			up = -v.normalized()
			right = Vector2(-up.y, up.x)
		wide = 1.0 - stretch
		tall = 1.0 + stretch
	var pts := PackedVector2Array()
	for i in 28:
		var a := i * TAU / 28.0
		var x := cos(a) * wide
		var y := sin(a)
		# Au sol, le dessous du slime s'aplatit contre la surface.
		if y < 0.0:
			y = -pow(-y, 0.45) if grounded else y * tall
		else:
			y *= tall
		pts.append(c + right * x * r + up * y * r)
	draw_colored_polygon(pts, Color(color, alpha))
	pts.append(pts[0])
	draw_polyline(pts, Color(color.darkened(0.4), alpha), 3.0, true)
	draw_circle(c + right * r * -0.4 + up * r * 0.5, r * 0.14, Color(1, 1, 1, 0.5 * alpha), true, -1.0, true)
	for side: float in [-1.0, 1.0]:
		var eye := c + right * side * r * 0.34 + up * r * 0.18 + look * r * 0.16
		draw_circle(eye, r * 0.25, Color(1, 1, 1, alpha), true, -1.0, true)
		draw_circle(eye + look * r * 0.1, r * 0.13, Color(0.08, 0.08, 0.12, alpha), true, -1.0, true)


func _draw_entity(e: Dictionary) -> void:
	var c: Vector2 = _shown.get("e%d" % e["id"], e["pos"])
	var r: float = e["radius"]
	var dir := Vector2.from_angle(e["angle"])
	var age: float = e["age"]
	match int(e["kind"]):
		Sim.Kind.GRENADE:
			var hot := fmod(age * (3.0 + age * 5.0), 1.0) > 0.5
			draw_circle(c, r + 2.0, Color("ff5d5d") if hot else Color("3f7d20"), true, -1.0, true)
			draw_circle(c - Vector2(3, 3), r * 0.35, Color(1, 1, 1, 0.5), true, -1.0, true)
		Sim.Kind.ARROW:
			draw_line(c - dir * 44.0, c, Color("6b4226"), 5.0, true)
			var n := dir.orthogonal()
			draw_colored_polygon([c + dir * 12.0, c + n * 8.0 - dir * 5.0, c - n * 8.0 - dir * 5.0], Color("f1f3f5"))
			draw_line(c - dir * 44.0, c - dir * 32.0, _color(e["owner"]), 10.0, true)
		Sim.Kind.HOLE:
			var open := clampf(age / 0.7, 0.15, 1.0)
			for i in 4:
				var a := _clock * (3.0 + i) + i * 1.7
				draw_arc(c, r * open * (1.3 + i * 0.75), a, a + 3.6, 24, Color("9b5de5", 0.7 - i * 0.15), 5.0, true)
			draw_circle(c, r * open * 1.1, Color("0b0614"), true, -1.0, true)
		Sim.Kind.GROW, Sim.Kind.SHRINK:
			var tint := Icons.TINTS[Abilities.GROW if e["kind"] == Sim.Kind.GROW else Abilities.SHRINK]
			draw_line(c - dir * 40.0, c, Color(tint, 0.45), r, true)
			draw_circle(c, r, tint, true, -1.0, true)
			draw_circle(c, r * 0.5, Color.WHITE, true, -1.0, true)
		Sim.Kind.MISSILE:
			var n := dir.orthogonal()
			draw_circle(c - dir * 18.0, 7.0 + 3.0 * sin(_clock * 40.0), Color("ffd166"))
			draw_colored_polygon([c + dir * 20.0, c + n * 8.0 + dir * 6.0, c + n * 8.0 - dir * 14.0,
					c - n * 8.0 - dir * 14.0, c - n * 8.0 + dir * 6.0], _color(e["owner"]))
		Sim.Kind.MINE:
			var armed := age > 1.0
			draw_circle(c, r, Color("343a46"), true, -1.0, true)
			var lit := armed and fmod(_clock, 0.6) < 0.3
			draw_circle(c, r * 0.45, Color("ff3b3b") if lit else Color("6a2020"), true, -1.0, true)
			if armed:
				draw_arc(c, 60.0, 0, TAU, 32, Color(1, 0.3, 0.3, 0.18), 2.0, true)
		Sim.Kind.TOTEM:
			draw_circle(c, 24.0 + 3.0 * sin(_clock * 3.0), Color("ffe066", 0.22))
			Icons.draw(self, Abilities.REVIVE, c, 20.0)
			draw_circle(c + Vector2(0, -8), 4.0, _color(e["owner"]), true, -1.0, true)


func _draw_hud() -> void:
	# Scores
	var ids := Net.players.keys()
	var width := minf(150.0, (SIZE.x - 60.0) / maxf(1.0, ids.size()))
	var x := SIZE.x / 2 - width * (ids.size() - 1) / 2.0
	var alive := {}
	for p: Dictionary in _state["players"]:
		alive[p["id"]] = p["flags"] & Snapshot.ALIVE != 0
	for id: int in ids:
		var fade := 1.0 if alive.get(id, false) else 0.35
		draw_circle(Vector2(x, 34), 20, Color(_color(id), fade), true, -1.0, true)
		_text(str(Net.players[id]["score"]), Vector2(x, 42), 24, Color(1, 1, 1, fade))
		_text(Net.players[id]["name"], Vector2(x, 76), 16, Color(1, 1, 1, fade))
		x += width

	var time: float = _state["time"]
	if time < Sim.START_DELAY:
		_text(str(ceili(Sim.START_DELAY - time)), SIZE / 2, 150, Color.WHITE)
	elif time < Sim.START_DELAY + 0.6:
		_text("BASTON !", SIZE / 2, 130, Color("ffd166"))
	elif time > Sim.SUDDEN_DEATH and time < Sim.SUDDEN_DEATH + 2.5:
		_text("L'EAU MONTE !", Vector2(SIZE.x / 2, 260), 84, Color("ff6b6b"))

	var me := {}
	for p: Dictionary in _state["players"]:
		if p["id"] == Net.my_id():
			me = p
	if me.is_empty():
		_text("Tu entres à la prochaine manche", Vector2(SIZE.x / 2, SIZE.y - 40), 30, Color.WHITE)
		return
	if not me["flags"] & Snapshot.ALIVE:
		return
	for i in Abilities.SLOTS:
		var c := Vector2(SIZE.x / 2 + (i - 1) * 110.0, SIZE.y - 72.0)
		var left: float = me["cooldowns"][i]
		draw_circle(c, 40, Color(0.08, 0.1, 0.16, 0.8), true, -1.0, true)
		Icons.draw(self, me["abilities"][i], c, 26)
		if left > 0.0:
			var pie := PackedVector2Array([c])
			for j in 25:
				pie.append(c + Vector2.from_angle(-PI / 2 - TAU * left * j / 24.0) * 40.0)
			if left > 0.02:
				draw_colored_polygon(pie, Color(0.05, 0.06, 0.1, 0.72))
		else:
			draw_arc(c, 40, 0, TAU, 40, Color("ffd166"), 3.0, true)
		_text((SLOT_PADS if using_pad else SLOT_KEYS)[i], c + Vector2(0, 62), 18, Color.WHITE)


func _text(text: String, at: Vector2, size: int, color: Color) -> void:
	var start := at - Vector2(300, 0)
	# Centre verticalement les très gros textes autour du point demandé.
	if size >= 80:
		start.y += size * 0.35
	draw_string_outline(_font, start, text, HORIZONTAL_ALIGNMENT_CENTER, 600, size, maxi(4, size / 8), Color(0.08, 0.1, 0.16, color.a))
	draw_string(_font, start, text, HORIZONTAL_ALIGNMENT_CENTER, 600, size, color)
