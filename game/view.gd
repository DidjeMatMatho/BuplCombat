extends Node2D
## Affiche les instantanés reçus de l'hôte. Ne contient aucune règle du jeu.

const Abilities = preload("res://game/abilities.gd")
const Background = preload("res://game/background.gd")
const Boil = preload("res://game/boil.gd")
const Fx = preload("res://game/fx.gd")
const Hats = preload("res://ui/hats.gd")
const Hud = preload("res://game/hud.gd")
const Icons = preload("res://ui/icons.gd")
const Ink = preload("res://ui/ink.gd")
const Maps = preload("res://game/maps.gd")
const PlatformView = preload("res://game/platform_view.gd")
const Post = preload("res://game/post.gd")
const Sfx = preload("res://game/sfx.gd")
const Sim = preload("res://game/sim.gd")
const Snapshot = preload("res://game/snapshot.gd")
const Water = preload("res://game/water.gd")

const SIZE := Sim.WORLD
const SPLIT_TIME := 0.32
const EMOTES: Array[String] = ["hé hé", "oups", "viens voir", "bien joué"]

var using_pad := false
var aim := 0.0
var reach := 400.0              ## Distance entre soi et le curseur.
var sfx: Sfx
var hud: Hud

var _state := {}
var _shown := {}                ## Positions lissées : clé -> Vector2
var _anim := {}                 ## Animation de chaque slime : id -> dictionnaire
var _grounds := {}              ## Nœud de chaque plateforme : id -> PlatformView
var _bubbles := {}              ## Émotes en cours : id -> [texte, temps restant]
var _splits: Array[Dictionary] = []  ## Mitoses en cours.
var _shake := 0.0
var _clock := 0.0
var _zoom := 0.0                ## Gros plan sur la dernière mort.
var _focus := SIZE / 2
var _flash := 0.0
var _boil := Boil.new()
var _bg: Background
var _fx: Fx
var _water: Water
var _post: Post
var _font: Font


func _ready() -> void:
	_font = ThemeDB.fallback_font
	sfx = Sfx.new()
	add_child(sfx)
	_bg = Background.new()
	_bg.show_behind_parent = true
	add_child(_bg)
	_bg.set_boil(_boil.backdrop)
	material = _boil.actors
	_fx = Fx.new()
	_fx.material = _boil.actors
	add_child(_fx)
	_water = Water.new()
	add_child(_water)
	_post = Post.new()
	add_child(_post)
	hud = Hud.new()
	add_child(hud)
	hud.view = self
	Net.snapshot_received.connect(_on_snapshot)
	Net.events_received.connect(_on_events)


func reset() -> void:
	_state = {}
	_shown.clear()
	_anim.clear()
	for id: int in _grounds:
		_grounds[id].queue_free()
	_grounds.clear()
	_bubbles.clear()
	_splits.clear()
	_fx.clear()
	hud.reset()
	_shake = 0.0
	_zoom = 0.0
	_flash = 0.0
	scale = Vector2.ONE
	position = Vector2.ZERO
	for loop: String in ["beam", "engine", "drill", "charge"]:
		sfx.set_loop(loop, 0.0)


func state() -> Dictionary:
	return _state


func my_position() -> Vector2:
	return _shown.get("p%d" % Net.my_id(), SIZE / 2)


func shown_position(p: Dictionary) -> Vector2:
	return _shown.get("p%d" % p["id"], p["pos"])


func color_of(id: int) -> Color:
	return Net.color_of(id)


func name_of(id: int) -> String:
	return Net.players[id]["name"] if Net.players.has(id) else "?"


func _on_snapshot(bytes: PackedByteArray) -> void:
	_state = Snapshot.decode(bytes)
	_bg.set_theme_name(Maps.LIST[_state["map"]]["theme"])


# --- Animation ---------------------------------------------------------------

func _process(delta: float) -> void:
	_clock += delta
	_boil.tick(delta)
	if not _state.is_empty():
		_smooth(delta)
		_animate(delta)
		_place_platforms(delta)
	for id: int in _bubbles.keys():
		_bubbles[id][1] -= delta
		if _bubbles[id][1] <= 0.0:
			_bubbles.erase(id)
	for s in _splits:
		s["life"] -= delta
	_splits = _splits.filter(func(s: Dictionary) -> bool: return s["life"] > 0.0)
	_shake = move_toward(_shake, 0.0, delta * 45.0)
	_flash = move_toward(_flash, 0.0, delta * 3.0)
	_zoom = move_toward(_zoom, 0.0, delta * 0.55)
	var grow := 1.0 + 0.22 * smoothstep(0.0, 0.8, _zoom)
	scale = Vector2.ONE * grow
	var jolt := Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake * float(Settings.get_value("shake"))
	position = (SIZE / 2 - _focus) * (grow - 1.0) + (SIZE / 2) * (1.0 - grow) + jolt
	_bg.offset = my_position() - SIZE / 2
	_fx.time_scale = 0.35 if _zoom > 0.5 else 1.0
	_update_post(delta)
	_water.update(_state.get("water", Sim.WATER_START), _bg.palette(), delta)
	queue_redraw()


func _smooth(delta: float) -> void:
	var weight := 1.0 - exp(-45.0 * delta)
	var keep := {}
	for group: Array in [["p", "players"], ["l", "platforms"], ["e", "entities"]]:
		for o: Dictionary in _state[group[1]]:
			if group[0] == "p" and o["flags"] & Snapshot.HIDDEN:
				continue  # L'hôte ne nous dit pas où il est.
			var key: String = group[0] + str(o["id"])
			var old: Vector2 = _shown.get(key, o["pos"])
			# Au-delà, c'est une téléportation : pas de glissade.
			var now: Vector2 = o["pos"] if old.distance_to(o["pos"]) > 180.0 else old.lerp(o["pos"], weight)
			keep[key] = now
			if group[0] == "p" and delta > 0.0:
				var a := _anim_of(o["id"])
				a["vel"] = (a["vel"] as Vector2).lerp((now - old) / delta, 0.25)
	_shown = keep


func _place_platforms(delta: float) -> void:
	var seen := {}
	for pl: Dictionary in _state["platforms"]:
		var id: int = pl["id"]
		seen[id] = true
		if not _grounds.has(id):
			_grounds[id] = PlatformView.new()
			_grounds[id].material = _boil.ground
			_grounds[id].setup(id, pl, _bg.palette())
			add_child(_grounds[id])
		_grounds[id].update(pl, _shown["l%d" % id], delta)
	for id: int in _grounds.keys():
		if not seen.has(id):
			_grounds[id].queue_free()
			_grounds.erase(id)


func _anim_of(id: int) -> Dictionary:
	if not _anim.has(id):
		_anim[id] = {"vel": Vector2.ZERO, "squash": 0.0, "speed": 0.0, "ground": true, "blink": randf_range(1, 4), "spin": 0.0, "trail": [], "step": 0.0}
	return _anim[id]


## Sens de la tête (visage et chapeau). En l'air elle se penche un peu, sans jamais
## basculer d'un coup quand la vitesse change de sens.
func _turn_head(p: Dictionary, a: Dictionary, grounded: bool, delta: float) -> void:
	var target: float = p["normal"]
	if not grounded:
		target = -PI / 2 + clampf((a["vel"] as Vector2).x / 2200.0, -0.35, 0.35)
	a["head"] = lerp_angle(a.get("head", target), target, 1.0 - exp(-(40.0 if grounded else 12.0) * delta))


func _animate(delta: float) -> void:
	var beams := 0.0
	var drills := 0.0
	var charge := 0.0
	for p: Dictionary in _state["players"]:
		var a := _anim_of(p["id"])
		if p["flags"] & Snapshot.HIDDEN:
			a["trail"] = []
			if p["act"] == Abilities.BEAM:
				beams = 1.0
				_fx.burst(p["point"], 2, Color("ff8fa3"), 420.0, 5.0, {"shape": 1, "life": 0.25})
			elif p["act"] == Abilities.TIME_STOP:
				charge = maxf(charge, p["charge"])
			continue
		var grounded: bool = p["flags"] & Snapshot.GROUNDED != 0
		if grounded != a["ground"]:
			# Rebond élastique à l'atterrissage, étirement au saut.
			a["speed"] += -7.0 if grounded else 6.0
			a["ground"] = grounded
		a["speed"] += (-a["squash"] * 320.0 - a["speed"] * 14.0) * delta
		a["squash"] = clampf(a["squash"] + a["speed"] * delta, -0.4, 0.4)
		_turn_head(p, a, grounded, delta)
		a["blink"] -= delta
		if a["blink"] < -0.12:
			a["blink"] = randf_range(1.5, 5.0)
		if not p["flags"] & Snapshot.ALIVE or p["flags"] & Snapshot.GONE:
			a["trail"] = []
			continue
		var c: Vector2 = _shown["p%d" % p["id"]]
		var act: int = p["act"]
		var phase: bool = p["flags"] & Snapshot.PHASE != 0
		a["spin"] += (a["vel"] as Vector2).x * delta / maxf(10.0, Sim.PLAYER_RADIUS * p["scale"])
		var fast: bool = act == Abilities.DASH or (phase and act in [Abilities.ROLL, Abilities.METEOR])
		var trail: Array = a["trail"]
		if fast:
			trail.append(c)
		if trail.size() > 9 or (not fast and not trail.is_empty()):
			trail.pop_front()
		var color := color_of(p["owner"])
		if grounded and p["flags"] & Snapshot.WALKING and act != Abilities.ROLL and not p["flags"] & Snapshot.INVISIBLE:
			a["step"] -= delta
			if a["step"] <= 0.0:
				a["step"] = 0.16
				var up := Vector2.from_angle(p["normal"])
				_fx.burst(c - up * Sim.PLAYER_RADIUS * p["scale"], 2, Color(color, 0.7), 70.0, 4.5, {"bias": up * 50.0, "life": 0.35})
		if act == Abilities.METEOR and phase:
			_fx.burst(c, 3, Color("ff9f1c"), 160.0, 11.0, {"color2": Color("ff4d2e"), "gravity": -200.0, "life": 0.35})
		elif act == Abilities.DRILL:
			drills = 1.0
			if phase:
				_fx.burst(c, 2, _bg.palette()["earth"], 320.0, 8.0, {"shape": 2, "life": 0.4})
		elif act == Abilities.BEAM and phase:
			beams = 1.0
			_fx.burst(p["point"], 2, Color("ff8fa3"), 420.0, 5.0, {"shape": 1, "life": 0.25})
		elif act == Abilities.TIME_STOP:
			charge = maxf(charge, p["charge"])
		elif act == Abilities.PUSH:
			_fx.burst(c - Vector2.from_angle(p["normal"]) * 30.0, 1, Icons.TINTS[Abilities.PUSH], 130.0, 5.0, {"gravity": -160.0})
	var engines := 0.0
	for e: Dictionary in _state["entities"]:
		if e["gone"]:
			continue
		var c: Vector2 = _shown["e%d" % e["id"]]
		match int(e["kind"]):
			Sim.Kind.ENGINE:
				if e["age"] < Sim.ENGINE_TIME - 0.3:
					engines = 1.0
					_fx.burst(c - Vector2.from_angle(e["angle"]) * 26.0, 2, Color("ffd166"), 340.0, 9.0,
							{"angle": e["angle"] + PI, "spread": 0.5, "color2": Color("ff5a1f"), "gravity": 0.0, "life": 0.3})
			Sim.Kind.MISSILE:
				_fx.burst(c - Vector2.from_angle(e["angle"]) * 18.0, 1, Color(0.85, 0.85, 0.9, 0.5), 40.0, 8.0, {"shape": 3, "gravity": -20.0, "life": 0.6})
			Sim.Kind.CLOUD:
				if e["phase"] == 1:
					_fx.burst(c, 2, Color("ffb347"), 200.0, 6.0, {"shape": 1, "life": 0.2, "area": 30.0})
	sfx.set_loop("beam", beams)
	sfx.set_loop("engine", engines)
	sfx.set_loop("drill", drills)
	sfx.set_loop("charge", charge, 0.6 + charge)


func _update_post(delta: float) -> void:
	var lights: Array[Vector2] = []
	var night := false
	var frozen := false
	if not _state.is_empty() and Net.phase == Net.Phase.PLAYING:
		night = _state["mod"] == Sim.Mod.NIGHT
		frozen = _state["freeze"] > 0.0
		if night:
			for p: Dictionary in _state["players"]:
				if p["flags"] & Snapshot.ALIVE and not p["flags"] & Snapshot.HIDDEN and (p["id"] == Net.my_id() or not p["flags"] & Snapshot.INVISIBLE):
					lights.append(_shown["p%d" % p["id"]] * scale + position)
	_post.update(delta, frozen, night, lights, _flash)


# --- Événements --------------------------------------------------------------

func _on_events(events: Array) -> void:
	for e: Array in events:
		_on_event(e[0], e[1], e[2])


func _on_event(what: String, pos: Vector2, value: Variant) -> void:
	if what not in ["kill", "emote", "ray", "shoot"]:
		sfx.play(what, pos)
	match what:
		"explosion":
			_fx.boom(pos, value)
			_fx.burst(pos, 12, Ink.INK, value * 7.0, 7.0, {"shape": 1, "life": 0.4})
			_add_shake(value * 0.13)
			_flash = maxf(_flash, 0.12)
		"death":
			var color := color_of(value)
			_fx.burst(pos, 16, color, 560.0, 17.0, {"life": 0.9})
			_fx.burst(pos, 7, Ink.INK, 700.0, 7.0, {"shape": 1, "life": 0.35})
			_add_shake(11.0)
			if value == Net.my_id():
				Settings.rumble(0.6, 1.0, 0.45)
				_flash = maxf(_flash, 0.4)
			_maybe_final_shot(pos)
		"kill":
			hud.add_kill(value[0], value[1], value[2])
			if value[1] == Net.my_id() and value[0] != Net.my_id():
				sfx.play("score", pos)
				Settings.rumble(0.3, 0.5, 0.18)
		"revive":
			_fx.ring(pos, 90.0, Ink.PAPER, 0.6)
			_fx.burst(pos, 10, Ink.PAPER, 320.0, 7.0, {"gravity": -300.0, "life": 1.0})
		"gust":
			for i in 2:
				_fx.ring(pos, value * (1.0 - i * 0.3), Ink.PAPER, 0.4)
			_fx.burst(pos, 22, Ink.PAPER, 900.0, 4.0, {"shape": 1, "gravity": 0.0, "life": 0.4, "drag": 3.0})
		"shock":
			_fx.ring(pos, value, Ink.PAPER, 0.4, 14.0)
			_fx.burst(pos, 26, _bg.palette()["earth"], 620.0, 11.0, {"shape": 2, "bias": Vector2(0, -260)})
			_add_shake(20.0)
		"ray":
			_fx.bolt(value[1], Icons.TINTS[value[0]], 0.3, 9.0)
			_fx.burst(value[1][-1], 12, Icons.TINTS[value[0]], 300.0, 6.0, {"gravity": 0.0})
			sfx.play("ray", pos)
		"shoot":
			sfx.play("shoot_heavy" if value in [Sim.Kind.BOULDER, Sim.Kind.HOLE] else "launch" if value == Sim.Kind.MISSILE else "shoot", pos)
			_fx.burst(pos, 6, Ink.PAPER, 160.0, 5.0, {"gravity": 0.0, "life": 0.25})
		"blink":
			_fx.ring(pos, 60.0, Icons.MOVE, 0.35)
			_fx.burst(pos, 18, Icons.MOVE, 260.0, 6.0, {"gravity": 0.0})
		"vanish":
			_fx.ring(pos, 80.0, Icons.TINTS[Abilities.BLINK_GUN], 0.4, 7.0, value == 1)
			_fx.burst(pos, 16, Icons.TINTS[Abilities.BLINK_GUN], 240.0, 6.0, {"gravity": 0.0, "area": 40.0})
		"split":
			if value[0] == 2:
				# Le terrain casse net, avec des miettes.
				_fx.burst(pos, 16, _bg.palette()["earth"], 380.0, 10.0, {"shape": 2, "life": 0.6})
				_add_shake(6.0)
			else:
				_start_split(value[0], value[1], value[2])
			_fx.burst(pos, 10, Ink.PAPER, 220.0, 5.0, {"gravity": 0.0, "life": 0.3})
		"gulp":
			_anim_of(value[0])["speed"] = 9.0
			_fx.burst(pos, 9, color_of(value[1]), 260.0, 7.0, {"life": 0.4})
			_fx.text(pos + Vector2(0, -30), "miam", Ink.PAPER, 40)
		"squash":
			_fx.burst(pos, 18, color_of(value), 700.0, 10.0, {"life": 0.5})
			_fx.text(pos + Vector2(0, -20), "splotch", Ink.PAPER, 34)
			_add_shake(9.0)
		"devour":
			_fx.ring(pos, 170.0 + value * 2.0, Ink.INK, 0.6, 12.0, true)
			_fx.burst(pos, 18, _bg.palette()["earth"], 420.0, 11.0, {"shape": 2, "life": 0.6})
			_add_shake(16.0)
		"dash":
			_fx.burst(pos, 14, color_of(value), 260.0, 8.0, {"life": 0.4})
		"rise":
			_fx.burst(pos, 14, Ink.PAPER, 300.0, 8.0, {"bias": Vector2(0, 200)})
		"dive":
			_fx.burst(pos, 8, Ink.INK, 400.0, 6.0, {"shape": 1, "life": 0.3})
		"splash":
			var liquid: Color = _bg.palette()["water"]
			_fx.burst(pos, 18, liquid.lightened(0.18), 560.0, 14.0, {"bias": Vector2(0, -330), "life": 0.8})
		"land":
			_fx.burst(pos, 8, _bg.palette()["grass"], 190.0, 5.0, {"life": 0.4})
		"thud":
			_fx.burst(pos, 14, _bg.palette()["earth"], 280.0, 7.0, {"shape": 2})
			_add_shake(7.0)
		"spike":
			_fx.burst(pos, 16, Ink.PAPER, 420.0, 7.0, {"shape": 2, "life": 0.5})
			_add_shake(5.0)
		"resize":
			_fx.ring(pos, 80.0, Icons.TINTS[value], 0.4, 7.0, value == Abilities.SHRINK)
		"smoke":
			_fx.burst(pos, 14, Color("d9ccb0"), 260.0, 26.0, {"shape": 3, "gravity": 0.0})
		"hit", "stick", "bounce":
			_fx.burst(pos, 7, _bg.palette()["earth"].lightened(0.25), 190.0, 4.5, {"shape": 2, "life": 0.4})
		"crumble":
			_fx.burst(pos, 14, _bg.palette()["earth"], 240.0, 9.0, {"shape": 2})
		"place", "grab":
			_fx.burst(pos, 10, _bg.palette()["grass"], 190.0, 5.0)
		"alert":
			_fx.text(pos + Vector2(0, -20), "!", Icons.HIT, 60, 0.5)
		"merge":
			_fx.ring(pos, 150.0, Icons.TINTS[Abilities.BLACK_HOLE], 0.6, 12.0, true)
			_add_shake(8.0)
		"pop":
			_fx.burst(pos, 20, color_of(value), 360.0, 8.0)
			_fx.text(pos, "raté", Ink.PAPER, 34)
		"fizzle":
			_fx.burst(pos, 14, Ink.INK, 160.0, 7.0, {"shape": 3, "gravity": -40.0})
		"freeze":
			_fx.ring(pos, 1500.0, Ink.PAPER, 0.7, 30.0)
			hud.announce("%s arrête le temps" % name_of(value))
		"unfreeze":
			hud.announce("Ça repart")
		"flood":
			hud.announce("L'eau monte" if _bg.palette()["air"] != "braises" else "La lave monte")
		"emote":
			_bubbles[value[0]] = [EMOTES[value[1]], 1.8]
			sfx.play("emote_%d" % value[1], pos)


func _add_shake(amount: float) -> void:
	_shake = minf(30.0, maxf(_shake, amount))


## Gros plan et ralenti quand la manche vient de se jouer.
func _maybe_final_shot(pos: Vector2) -> void:
	if _state.is_empty() or _zoom > 0.0:
		return
	# Un camp : une équipe, ou un joueur quand chacun joue pour soi.
	var alive := {}
	var total := {}
	for p: Dictionary in _state["players"]:
		if p["id"] == p["owner"]:
			var side := Vector2i(maxi(-1, Net.team_of(p["id"])), 0 if Net.team_count else p["id"])
			total[side] = true
			if p["flags"] & Snapshot.ALIVE:
				alive[side] = true
	if total.size() > 1 and alive.size() <= 1:
		_zoom = 1.0
		_focus = pos.clamp(Vector2(300, 200), SIZE - Vector2(300, 200))
		sfx.play("final", pos)


# --- Dessin ------------------------------------------------------------------

func _draw() -> void:
	if _state.is_empty():
		return
	for s in _splits:
		_draw_split(s)
	for e: Dictionary in _state["entities"]:
		if e["kind"] != Sim.Kind.CLOUD:
			_draw_entity(e)
	for p: Dictionary in _state["players"]:
		if p["flags"] & Snapshot.ALIVE and not p["flags"] & (Snapshot.GONE | Snapshot.HIDDEN) and p["owner"] != Net.my_id():
			_draw_player(p)
	# La fumée passe devant les joueurs : c'est tout son intérêt.
	# L'encre de tous les nuages d'abord : ils se fondent en une seule masse.
	for ink: bool in [true, false]:
		for e: Dictionary in _state["entities"]:
			if e["kind"] == Sim.Kind.CLOUD:
				_draw_cloud(e, ink)
	# Soi-même par-dessus, pour ne pas se perdre.
	for p: Dictionary in _state["players"]:
		if p["flags"] & Snapshot.ALIVE and not p["flags"] & Snapshot.GONE and p["owner"] == Net.my_id():
			_draw_player(p)
	for id: int in _bubbles:
		if _shown.has("p%d" % id):
			_draw_bubble(_shown["p%d" % id], _bubbles[id][0], _bubbles[id][1])


# --- Slimes ------------------------------------------------------------------

func _draw_player(p: Dictionary) -> void:
	var id: int = p["id"]
	var owner: int = p["owner"]
	var mine := id == Net.my_id()
	var flags: int = p["flags"]
	var alpha := 1.0
	if flags & Snapshot.INVISIBLE:
		if not mine:
			return
		alpha = 0.3
	if id != owner:
		alpha *= 0.88
	var c: Vector2 = _shown.get("p%d" % id, p["pos"])
	var r: float = Sim.PLAYER_RADIUS * p["scale"]
	var color := color_of(owner)
	var act: int = p["act"]
	var phase: bool = flags & Snapshot.PHASE != 0
	var look := Vector2.from_angle(aim if mine else p["aim"])
	var a := _anim_of(id)

	if flags & Snapshot.ROPED:
		_draw_rope(c, p["point"])
	var trail: Array = a["trail"]
	for i in trail.size():
		var t := float(i + 1) / trail.size()
		if i % 2 == 0:
			draw_circle(trail[i], r * (0.2 + 0.6 * t), Color(color, alpha))
	if act >= 0:
		_draw_act_under(p, c, r, look, mine)
	match act:
		Abilities.ROCK: _draw_rock(c, r, color, a["spin"])
		Abilities.PLATFORM: _draw_built(p, c, color)
		Abilities.DRILL: _draw_drill(c, r, color, Vector2.from_angle(p["normal"]))
		_: _draw_slime(p, c, r, color, look, alpha, a, owner)
	if flags & Snapshot.SHIELD:
		var around := Ink.blot(c, r + 11.0, int(_clock * 6.0), 20)
		for i in range(0, 20, 2):
			draw_line(around[i], around[i + 1], Ink.PAPER, 4.5, true)
	if act >= 0:
		_draw_act_over(p, c, r, look, phase)
	if Settings.get_value("names") and not mine:
		var top := c + Vector2(0, -r - (34.0 if Net.players.has(owner) and Net.players[owner]["hat"] > 0 else 18.0) * maxf(1.0, p["scale"]))
		_text(name_of(owner), top, 24, Color(Ink.PAPER, alpha))
		if _is_leader(owner):
			_draw_crown(top + Vector2(0, -26), alpha)
	if mine:
		if _state["time"] < Sim.START_DELAY + 1.2:
			var y := -r - 74.0 + sin(_clock * 7.0) * 8.0
			Ink.shape(self, PackedVector2Array([c + Vector2(-8, y - 44), c + Vector2(9, y - 42), c + Vector2(7, y - 20), c + Vector2(20, y - 21), c + Vector2(1, y), c + Vector2(-20, y - 18), c + Vector2(-7, y - 20)]), Ink.PAPER, 3.5)
		if Settings.get_value("aim_line"):
			for i in 3:
				var at := c + look * (r + 24.0 + i * 26.0)
				draw_line(at, at + look * 13.0, Ink.INK, 7.0, true)
				draw_line(at + look, at + look * 12.0, Ink.PAPER, 3.5, true)


func _is_leader(id: int) -> bool:
	if not Net.players.has(id) or Net.players[id]["score"] == 0:
		return false
	for other: int in Net.players:
		if other != id and Net.players[other]["score"] >= Net.players[id]["score"]:
			return false
	return true


func _draw_crown(at: Vector2, alpha: float) -> void:
	var pts := PackedVector2Array([at + Vector2(-14, 4), at + Vector2(-16, -11), at + Vector2(-7, -4), at + Vector2(0, -15),
			at + Vector2(7, -4), at + Vector2(16, -11), at + Vector2(14, 4)])
	Ink.shape(self, pts, Color(Color("ecb935"), alpha), 2.5)


func _draw_slime(p: Dictionary, c: Vector2, r: float, color: Color, look: Vector2, alpha: float, a: Dictionary, owner: int) -> void:
	var up := Vector2.from_angle(a.get("head", p["normal"]))
	var head := up
	var grounded: bool = p["flags"] & Snapshot.GROUNDED != 0
	var act: int = p["act"]
	var squash: float = a["squash"]
	var v: Vector2 = a["vel"]
	var wide := 1.08 - squash * 0.8
	var tall := 1.0 + squash
	var wobble := 0.0
	if act == Abilities.ROLL:
		up = Vector2.from_angle(a["spin"] - PI / 2)
		head = up
		wide = 1.0
		tall = 1.0
		grounded = false
	elif grounded:
		var walking: bool = p["flags"] & Snapshot.WALKING != 0
		var wave := sin(_clock * (16.0 if walking else 3.6) + p["id"]) * (0.07 if walking else 0.035)
		wide += wave
		tall -= wave
		wobble = 1.0
	else:
		var stretch := clampf(v.length() / 3200.0, 0.0, 0.28)
		if v.length() > 60.0:
			up = -v.normalized() if v.y > 0.0 else v.normalized()
		wide -= stretch
		tall += stretch
	if act in [Abilities.GRENADE, Abilities.BOW, Abilities.SMOKE, Abilities.THROW, Abilities.ROLL, Abilities.TIME_STOP]:
		# Tremble de plus en plus pendant la charge.
		c += Vector2(randf_range(-1, 1), randf_range(-1, 1)) * p["charge"] * 2.0
	var right := Vector2(-up.y, up.x)
	var pts := PackedVector2Array()
	var lit := PackedVector2Array()
	# L'ombre reste en bas à droite du monde, quelle que soit la posture.
	var shift := Vector2(-0.09, -0.1) * r
	for i in 32:
		var t := i * TAU / 32.0
		var x := cos(t) * wide
		var y := sin(t)
		# Au sol, le dessous du slime s'aplatit contre la surface.
		if y < 0.0:
			y = -pow(-y, 0.45) if grounded else y * tall
		else:
			y *= tall
		var ripple := 1.0 + sin(t * 3.0 + _clock * 5.0 + p["id"]) * 0.012 * wobble
		pts.append(c + (right * x + up * y) * r * ripple)
		lit.append(c + shift + (right * x + up * y) * r * ripple * 0.86)
	Ink.shape(self, pts, Color(color.darkened(0.2), alpha), 3.6 * clampf(p["scale"], 0.7, 2.5))
	draw_colored_polygon(lit, Color(color, alpha))
	# Le corps s'étire selon la vitesse ; la tête, elle, reste en haut.
	right = Vector2(-head.y, head.x)
	_draw_face(p, c, r, head, right, look, alpha, a, owner)
	if Net.players.has(owner):
		var facing := 1.0 if look.dot(right) >= 0.0 else -1.0
		var top := 1.0 / Vector2(head.dot(up) / tall, head.cross(up) / wide).length()
		Hats.draw(self, Net.players[owner]["hat"], c + head * r * (0.86 * top), head, r, facing, _clock, alpha)


func _draw_face(p: Dictionary, c: Vector2, r: float, up: Vector2, right: Vector2, look: Vector2, alpha: float, a: Dictionary, owner: int) -> void:
	var mood := 0
	if _bubbles.has(p["id"]):
		mood = 3
	elif p["act"] >= 0:
		mood = 1
	elif not p["flags"] & Snapshot.GROUNDED and (a["vel"] as Vector2).y > 620.0:
		mood = 2
	var kind: int = Net.players[owner]["color"] if Net.players.has(owner) else 0
	Ink.face(self, kind, c, r, up, right * look.dot(right) + up * look.dot(up), mood, a["blink"] < 0.0, alpha)


func _draw_rock(c: Vector2, r: float, color: Color, spin: float) -> void:
	var pts := PackedVector2Array()
	for i in 11:
		var d := Vector2.from_angle(i * TAU / 11.0 + spin)
		pts.append(c + d * r * (1.14 if i % 2 else 0.98))
	Ink.shape(self, pts, Color("a39a90"), 4.0)
	for i in 3:
		var d := Vector2.from_angle(spin + i * 2.1)
		draw_polyline([c + d * r * 0.95, c + d.rotated(0.25) * r * 0.62, c + d.rotated(-0.1) * r * 0.42], Ink.INK, 3.0, true)
	draw_circle(c, r * 0.36, color, true, -1.0, true)
	for side: float in [-1.0, 1.0]:
		var eye := c + Vector2(side * r * 0.14, 0).rotated(spin)
		draw_circle(eye, r * 0.1, Color.WHITE)
		draw_circle(eye, r * 0.05, Color.BLACK)


func _draw_built(p: Dictionary, c: Vector2, color: Color) -> void:
	var size: Vector2 = p["point"]
	var r: float = Sim.PLAYER_RADIUS * p["scale"] * 0.45
	draw_set_transform(c, p["normal"] + PI / 2)
	Ink.shape(self, PlatformView.outline(size.x - r, size.y - r, r), color, 4.0)
	draw_set_transform(Vector2.ZERO)
	Ink.face(self, Net.players[p["owner"]]["color"] if Net.players.has(p["owner"]) else 0, c, clampf(minf(size.x, size.y) * 0.9, 18.0, 60.0), Vector2.from_angle(p["normal"]), Vector2.ZERO, 1, false)


func _draw_drill(c: Vector2, r: float, color: Color, back: Vector2) -> void:
	var n := back.orthogonal()
	Ink.shape(self, Ink.blot(c + back * r * 0.35, r * 0.85, 2), color, 3.6)
	var tip := c - back * r * 1.75
	draw_colored_polygon([c + n * r * 0.85, tip, c - n * r * 0.85], Color("c9c1b1"))
	for i in 4:
		var t := fposmod(_clock * 3.0 + i * 0.25, 1.0)
		var at := c.lerp(tip, t)
		var w := r * 0.85 * (1.0 - t)
		draw_line(at + n * w - back * 4.0, at - n * w + back * 4.0, Ink.INK, 3.4, true)
	draw_polyline([c + n * r * 0.85, tip, c - n * r * 0.85, c + n * r * 0.85], Ink.INK, 4.0, true)
	for side: float in [-1.0, 1.0]:
		draw_circle(c + back * r * 0.5 + n * side * r * 0.3, r * 0.12, Ink.INK, true, -1.0, true)


func _draw_rope(from: Vector2, to: Vector2) -> void:
	var pts := PackedVector2Array()
	var n := (to - from).normalized().orthogonal()
	for i in 13:
		var t := i / 12.0
		pts.append(from.lerp(to, t) + n * sin(t * PI * 3.0 + _clock * 18.0) * 4.0 * sin(t * PI))
	draw_polyline(pts, Ink.INK, 7.0, true)
	draw_polyline(pts, Color("d9b57c"), 3.0, true)


## Ce qui se dessine sous le slime : visées, faisceaux.
func _draw_act_under(p: Dictionary, c: Vector2, r: float, look: Vector2, mine: bool) -> void:
	var act: int = p["act"]
	var tint := Icons.TINTS[act]
	match act:
		Abilities.BEAM:
			var end: Vector2 = p["point"]
			if p["flags"] & Snapshot.PHASE:
				var pulse := 1.0 + 0.22 * sin(_clock * 45.0)
				draw_line(c, end, Ink.INK, 34.0 * pulse, true)
				draw_line(c, end, tint, 24.0 * pulse, true)
				draw_line(c, end, Ink.PAPER, 8.0 * pulse, true)
				Ink.shape(self, Ink.blot(end, 22.0 * pulse, int(_clock * 12.0), 9), Ink.PAPER, 5.0)
			else:
				draw_line(c, c + look * 900.0, Color(tint, 0.35), 2.0, true)
				# La boule grossit pendant la charge, les traits s'y engouffrent.
				var charge := clampf(p["act_t"] / Sim.BEAM_WINDUP, 0.0, 1.0) if p.has("act_t") else 0.6
				var tip := c + look * (r + 14.0)
				for i in 6:
					var u := fposmod(i * 0.37 + _clock * 3.0, 1.0)
					var a := i * TAU / 6.0 + 0.4
					Ink.stroke(self, tip + Vector2.from_angle(a) * (62.0 - u * 40.0), tip + Vector2.from_angle(a) * (44.0 - u * 34.0), 5.0, tint)
				Ink.shape(self, Ink.blot(tip, 7.0 + 15.0 * charge, int(_clock * 12.0), 9), Ink.PAPER, 5.0)
		Abilities.MAGNET:
			var n := look.orthogonal()
			for i in 6:
				var t := 1.0 - fposmod(_clock * 1.6 + i / 6.0, 1.0)
				var far := t * Sim.MAGNET_RANGE
				var w := 34.0 + far * 0.13
				draw_line(c + look * far + n * w, c + look * far - n * w, Color(tint, 0.4 * (1.0 - t)), 3.0, true)
			draw_line(c + n * 30.0, c + look * Sim.MAGNET_RANGE + n * 128.0, Color(tint, 0.18), 2.0, true)
			draw_line(c - n * 30.0, c + look * Sim.MAGNET_RANGE - n * 128.0, Color(tint, 0.18), 2.0, true)
		Abilities.BLINK_GUN, Abilities.GROWTH, Abilities.SHRINK, Abilities.DUPLICATOR:
			draw_line(c + look * r, c + look * (1100.0 if mine else 160.0), Color(tint, 0.35 + 0.15 * sin(_clock * 20.0)), 2.5, true)


## Ce qui se dessine par-dessus : armes tenues, jauges de charge.
func _draw_act_over(p: Dictionary, c: Vector2, r: float, look: Vector2, phase: bool) -> void:
	var act: int = p["act"]
	var charge: float = p["charge"]
	var tint := Icons.TINTS[act]
	var hand := c + look * (r + 9.0)
	var n := look.orthogonal()
	match act:
		Abilities.BOW:
			var pull := look * -13.0 * charge
			draw_arc(hand - look * 12.0, 25.0, look.angle() - 1.15, look.angle() + 1.15, 14, Color("7a4b2a"), 5.0, true)
			var top := hand - look * 12.0 + Vector2.from_angle(look.angle() - 1.15) * 25.0
			var low := hand - look * 12.0 + Vector2.from_angle(look.angle() + 1.15) * 25.0
			draw_polyline([top, hand + pull - look * 4.0, low], Color.WHITE, 1.8, true)
			draw_line(hand + pull, hand + pull + look * 32.0, Color("e8c39e"), 4.0, true)
		Abilities.GRENADE, Abilities.SMOKE:
			if act == Abilities.SMOKE:
				draw_circle(hand, 10.0, Color("8a93a6"), true, -1.0, true)
			_draw_arc_preview(p, c, look, charge)
		Abilities.BLINK_GUN, Abilities.GROWTH, Abilities.SHRINK, Abilities.DUPLICATOR:
			draw_line(hand - look * 8.0, hand + look * 16.0, Color("39415a"), 13.0, true)
			draw_circle(hand + look * 18.0, 7.0 + 2.0 * sin(_clock * 18.0), tint, true, -1.0, true)
		Abilities.MAGNET:
			for side: float in [-1.0, 1.0]:
				draw_line(hand + n * side * 13.0 - look * 6.0, hand + n * side * 13.0 + look * 8.0, tint, 9.0)
				draw_line(hand + n * side * 13.0 + look * 8.0, hand + n * side * 13.0 + look * 16.0, Color.WHITE, 9.0)
			draw_line(hand + n * 17.0 - look * 6.0, hand - n * 17.0 - look * 6.0, tint, 9.0)
		Abilities.MISSILE:
			draw_rect(Rect2(hand - Vector2(9, 7), Vector2(18, 14)), Color("39415a"))
			draw_circle(hand, 3.5, Color("ff3b3b") if fmod(_clock, 0.3) < 0.15 else Color("7a1f1f"))
		Abilities.TIME_STOP:
			for i in 2:
				draw_arc(c, r + 20.0 + i * 13.0, -PI / 2, -PI / 2 + TAU * charge, 40, Color(tint, 0.9 - i * 0.4), 6.0 - i * 2.0, true)
			for i in 12:
				var d := Vector2.from_angle(i * TAU / 12.0)
				draw_line(c + d * (r + 42.0), c + d * (r + 50.0), Color(tint, 0.7), 3.0, true)
			var hand_dir := Vector2.from_angle(-PI / 2 + _clock * (2.0 + charge * 26.0))
			draw_line(c + hand_dir * (r + 8.0), c + hand_dir * (r + 40.0), Color.WHITE, 3.5, true)
		Abilities.PUSH:
			for i in 2:
				draw_arc(c - Vector2.from_angle(p["normal"]) * r, 30.0 + fposmod(_clock * 60.0 + i * 24.0, 48.0), 0, TAU, 28, Color(tint, 0.45), 3.0, true)
		Abilities.METEOR:
			if not phase:
				draw_arc(c, r + 12.0, 0, TAU * maxf(0.05, charge), 30, tint, 5.0, true)
				draw_line(c, c + Vector2(clampf(look.x, -0.8, 0.8), maxf(look.y, 0.6)).normalized() * 700.0, Color(tint, 0.3), 3.0, true)
	if act in [Abilities.GRENADE, Abilities.BOW, Abilities.SMOKE, Abilities.THROW, Abilities.ROLL] and not phase:
		draw_arc(c, r + 13.0, -PI / 2, TAU - PI / 2, 30, Color(0, 0, 0, 0.3), 5.0, true)
		draw_arc(c, r + 13.0, -PI / 2, -PI / 2 + TAU * maxf(0.02, charge), 30, Color.WHITE if charge >= 1.0 and fmod(_clock, 0.2) < 0.1 else tint, 5.0, true)


func _draw_arc_preview(p: Dictionary, c: Vector2, look: Vector2, charge: float) -> void:
	if p["id"] != Net.my_id():
		return
	var v := look * lerpf(480.0, 1350.0 if p["act"] == Abilities.GRENADE else 1200.0, charge)
	for i in range(1, 11):
		var t := i * 0.055
		draw_circle(c + v * t + Vector2(0, 650.0 * t * t), 4.0 - i * 0.28, Color(1, 1, 1, 0.7 - i * 0.055))


## Mitose d'un joueur ou d'un objet : un col de matière relie encore les deux moitiés, puis se rompt.
func _draw_split(s: Dictionary) -> void:
	var key: String = ["p%d", "e%d"][s["kind"]]
	var a: Vector2 = _shown.get(key % s["a"], Vector2.INF)
	var b: Vector2 = _shown.get(key % s["b"], Vector2.INF)
	if a == Vector2.INF or b == Vector2.INF or a.distance_to(b) < 1.0:
		return
	var left: float = s["life"] / SPLIT_TIME
	var n := (b - a).normalized().orthogonal()
	var top := PackedVector2Array()
	var low := PackedVector2Array()
	for i in 13:
		var t := i / 12.0
		var pinch := maxf(0.06, lerpf(1.0, left * left, sin(t * PI)))
		top.append(a.lerp(b, t) + n * s["width"] * pinch)
		low.append(a.lerp(b, t) - n * s["width"] * pinch)
	low.reverse()
	Ink.shape(self, top + low, s["color"], 3.6)


func _start_split(kind: int, a: int, b: int) -> void:
	var width := 9.0
	var color := Ink.INK
	match kind:
		0:
			for p: Dictionary in _state["players"]:
				if p["id"] == a:
					width = Sim.PLAYER_RADIUS * p["scale"] * 0.8
					color = color_of(p["owner"])
			_anim_of(a)["speed"] = 6.0
			_anim_of(b)["speed"] = 6.0
		1:
			a &= 0xffff
			b &= 0xffff
	_splits.append({"kind": kind, "a": a, "b": b, "life": SPLIT_TIME, "width": width, "color": color})


func _draw_bubble(c: Vector2, text: String, left: float) -> void:
	var pop := minf(1.0, (1.8 - left) * 9.0) * minf(1.0, left * 5.0)
	var w := _font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, 30).x + 36.0
	draw_set_transform(c + Vector2(0, -92), sin(_clock * 9.0) * 0.04, Vector2.ONE * maxf(0.01, pop))
	Ink.shape(self, PackedVector2Array([Vector2(-w / 2, -26), Vector2(w / 2 - 5, -29), Vector2(w / 2, 13), Vector2(8, 15), Vector2(-5, 36), Vector2(-10, 16), Vector2(-w / 2 + 4, 17)]), Ink.PAPER, 3.5)
	draw_string(_font, Vector2(-w / 2, 4), text, HORIZONTAL_ALIGNMENT_CENTER, w, 30, Ink.INK)
	draw_set_transform(Vector2.ZERO)


# --- Objets ------------------------------------------------------------------

func _draw_entity(e: Dictionary) -> void:
	var c: Vector2 = _shown.get("e%d" % e["id"], e["pos"])
	var r: float = e["radius"]
	var dir := Vector2.from_angle(e["angle"])
	var n := dir.orthogonal()
	var age: float = e["age"]
	var tint := color_of(e["owner"])
	if e["gone"]:
		draw_arc(c, r + 5.0, _clock * 3.0, _clock * 3.0 + 4.0, 16, Color(Icons.TINTS[Abilities.BLINK_GUN], 0.6), 3.0, true)
		return
	match int(e["kind"]):
		Sim.Kind.GRENADE, Sim.Kind.SMOKE:
			var smoke: bool = e["kind"] == Sim.Kind.SMOKE
			var hot := not smoke and fmod(age * (2.0 + age * 2.5), 1.0) > 0.5
			var turn := Vector2.from_angle(_clock * 6.0 + e["id"])
			draw_line(c + turn * r, c + turn * (r + 9.0), Ink.INK, 11.0)
			Ink.shape(self, Ink.blot(c, r + 2.0, 1, 14), Ink.PAPER if hot else Color("a89a84") if smoke else Color("6f7f3a"), 3.5)
			draw_line(c - turn.orthogonal() * r * 0.7, c + turn.orthogonal() * r * 0.7, tint, 5.0, true)
		Sim.Kind.ARROW:
			var s := r / 7.0
			var fade := 1.0 if e["phase"] == 0 else clampf((9.0 - age) * 1.0, 0.0, 1.0) if age > 8.0 else 1.0
			draw_line(c - dir * 44.0 * s, c, Color(Color("6b4226"), fade), 5.0 * s, true)
			draw_colored_polygon([c + dir * 13.0 * s, c + n * 8.0 * s - dir * 5.0 * s, c - n * 8.0 * s - dir * 5.0 * s], Color(Color("f1f3f5"), fade))
			for side: float in [-1.0, 1.0]:
				draw_line(c - dir * 34.0 * s, c - dir * 47.0 * s + n * side * 8.0 * s, Color(tint, fade), 4.5 * s, true)
				draw_line(c - dir * 27.0 * s, c - dir * 40.0 * s + n * side * 8.0 * s, Color(tint, fade), 4.5 * s, true)
		Sim.Kind.HOLE:
			var open := clampf(age / 0.7, 0.15, 1.0)
			var glow := Icons.TINTS[Abilities.BLACK_HOLE]
			for i in 9:
				# Des coups de pinceau aspirés en spirale.
				var u := fposmod(i / 9.0 - _clock * 0.55, 1.0)
				var a := i * 2.4 - u * 2.6
				var far := r * open * (1.1 + u * 2.6)
				Ink.stroke(self, c + Vector2.from_angle(a) * far, c + Vector2.from_angle(a + 0.62) * far * 0.8, 9.0 * sqrt(maxf(1.0, r / 26.0)) * (1.0 - u * 0.6), Ink.INK)
			draw_colored_polygon(Ink.blot(c, r * open * 1.2, int(_clock * 8.0)), Ink.INK)
			draw_circle(c, r * open * 0.3, tint, true, -1.0, true)
		Sim.Kind.MISSILE:
			var s := r / 11.0
			Ink.stroke(self, c - dir * 12.0 * s, c - dir * (34.0 + randf() * 12.0) * s, 15.0 * s, Color("e0632f"))
			draw_polyline([c + dir * 24.0 * s, c + n * 9.0 * s + dir * 6.0 * s, c + n * 17.0 * s - dir * 18.0 * s, c - n * 17.0 * s - dir * 18.0 * s, c - n * 9.0 * s + dir * 6.0 * s, c + dir * 24.0 * s], Ink.INK, 7.0 * s, true)
			for side: float in [-1.0, 1.0]:
				draw_colored_polygon([c + n * side * 7.0 * s - dir * 4.0 * s, c + n * side * 16.0 * s - dir * 17.0 * s, c + n * side * 7.0 * s - dir * 14.0 * s], tint.darkened(0.3))
			draw_colored_polygon([c + n * 8.0 * s + dir * 6.0 * s, c + n * 8.0 * s - dir * 14.0 * s,
					c - n * 8.0 * s - dir * 14.0 * s, c - n * 8.0 * s + dir * 6.0 * s], Ink.PAPER)
			draw_colored_polygon([c + dir * 22.0 * s, c + n * 8.0 * s + dir * 6.0 * s, c - n * 8.0 * s + dir * 6.0 * s], tint)
		Sim.Kind.MINE:
			var armed := age > Sim.MINE_ARM
			var angry: bool = e["phase"] == 1
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8.0 + _clock * (0.6 if not angry else 9.0))
				draw_line(c + d * r * 0.8, c + d * r * 1.45, Ink.INK, 5.0, true)
			draw_circle(c, r + 2.0, Ink.INK, true, -1.0, true)
			draw_circle(c, r, Color("8d8478"), true, -1.0, true)
			var lit := angry or (armed and fmod(_clock, 0.6) < 0.3)
			draw_circle(c, r * 0.45, Icons.HIT if lit else Ink.INK, true, -1.0, true)
			if armed:
				for i in 12:
					var a := i * TAU / 12.0
					draw_arc(c, Sim.MINE_RANGE * r / 14.0, a, a + 0.2, 4, Icons.HIT if angry else Color(Ink.INK, 0.45), 3.5)
		Sim.Kind.TOTEM:
			# Une petite croix de bois, avec la couleur de son propriétaire.
			for w: Array in [[15.0, Ink.INK], [8.0, Color("b98d5f")]]:
				draw_line(c + Vector2(1, 24), c + Vector2(-2, -30), w[1], w[0])
				draw_line(c + Vector2(-19, -12), c + Vector2(18, -15), w[1], w[0])
			draw_line(c + Vector2(-9, -3), c + Vector2(8, -4), tint, 7.0)
		Sim.Kind.ENGINE:
			var up := -dir
			var side := up.orthogonal()
			draw_colored_polygon([c + side * r * 1.1 - up * r * 0.6, c - side * r * 1.1 - up * r * 0.6, c - side * r * 0.7 + up * r * 0.7, c + side * r * 0.7 + up * r * 0.7], Ink.INK)
			draw_colored_polygon([c + side * r * 0.6 + up * r * 0.6, c - side * r * 0.6 + up * r * 0.6, c - side * r * 1.0 + up * r * 1.6, c + side * r * 1.0 + up * r * 1.6], Color("8d8478"))
			draw_line(c + side * r * 0.9, c - side * r * 0.9, tint, 5.0, true)
		Sim.Kind.SPIKE:
			_draw_spike(c, dir, n, age, r / 4.0)
		Sim.Kind.BOULDER:
			var turn: float = _clock * 5.0 + e["id"]
			var earth: Color = _bg.palette()["earth"]
			var pts := PackedVector2Array()
			for i in 8:
				pts.append(c + Vector2.from_angle(i * TAU / 8.0 + turn) * r * (1.12 if i % 2 else 0.94))
			Ink.shape(self, pts, earth.lightened(0.08), 3.5)
			draw_colored_polygon([pts[0], pts[1], pts[2], pts[3]], _bg.palette()["grass"])
		Sim.Kind.COIL:
			_draw_coil(e, c, r, tint)
		Sim.Kind.MARKER:
			for i in 3:
				var rise := fposmod(_clock * 0.8 + i / 3.0, 1.0)
				draw_set_transform(c + Vector2(0, 8.0 - rise * 44.0), 0.0, Vector2(1, 0.32))
				draw_arc(Vector2.ZERO, 24.0, 0, TAU, 28, Color(Icons.TINTS[Abilities.TELEPORT], 0.9 * (1.0 - rise)), 4.5, true)
			draw_set_transform(Vector2.ZERO)
			draw_circle(c, 7.0, tint, true, -1.0, true)
		Sim.Kind.HOOK:
			draw_circle(c, 8.0, Ink.INK, true, -1.0, true)
			for side: float in [-1.0, 0.0, 1.0]:
				draw_line(c, c + dir.rotated(side * 0.8) * 18.0, Ink.INK, 4.5, true)


func _draw_spike(c: Vector2, dir: Vector2, n: Vector2, age: float, s: float) -> void:
	var length := Sim.spike_length(age) * s
	if length < 4.0:
		# Le sol tremble avant que la pointe ne sorte.
		for i in 3:
			draw_line(c + n * (i - 1) * 9.0, c + n * (i - 1) * 13.0 + dir * (8.0 + randf() * 12.0), Ink.INK, 4.5, true)
		return
	for side: float in [-1.0, 1.0]:
		draw_colored_polygon([c + n * side * 10.0 * s, c + (dir + n * side * 0.45) * length * 0.42, c + n * side * 26.0 * s], Color("8d8478"))
	draw_colored_polygon([c - n * 17.0 * s, c + dir * length, c], Ink.PAPER)
	draw_colored_polygon([c, c + dir * length, c + n * 17.0 * s], Color("c9c1b1"))
	draw_polyline([c - n * 17.0 * s, c + dir * length, c + n * 17.0 * s], Ink.INK, 4.5, true)


func _draw_coil(e: Dictionary, c: Vector2, r: float, tint: Color) -> void:
	var glow := Icons.TINTS[Abilities.TESLA]
	if e["link"] != 0 and e["age"] > Sim.COIL_ARM and e["id"] > e["link"]:
		for o: Dictionary in _state["entities"]:
			if o["id"] == e["link"] and not o["gone"]:
				_draw_lightning(c, _shown.get("e%d" % o["id"], o["pos"]), glow)
	Ink.shape(self, Ink.blot(c, r, 3, 14), Color("b98d5f"), 3.5)
	for i in 2:
		draw_arc(c, r * (0.45 + i * 0.3), 0.3, TAU - 0.2, 16, Ink.INK, 2.5, true)
	draw_circle(c, r * 0.32, tint, true, -1.0, true)


func _draw_lightning(a: Vector2, b: Vector2, glow: Color) -> void:
	var n := (b - a).normalized().orthogonal()
	var steps := clampi(int(a.distance_to(b) / 34.0), 3, 40)
	for strand in 2:
		var pts := PackedVector2Array([a])
		for i in range(1, steps):
			pts.append(a.lerp(b, float(i) / steps) + n * randf_range(-15, 15))
		pts.append(b)
		draw_polyline(pts, Ink.INK, 10.0 - strand * 4.0, true)
		draw_polyline(pts, Color("f0c04a"), 5.0 - strand * 2.0, true)


func _draw_cloud(e: Dictionary, ink: bool) -> void:
	if e["gone"]:
		return
	var c: Vector2 = _shown.get("e%d" % e["id"], e["pos"])
	var r: float = e["radius"] * clampf(e["age"] * 3.0, 0.2, 1.0)
	var hot: bool = e["phase"] == 1
	var base := Color("e0632f") if hot else Color("d9ccb0")
	for i in 5:
		var d := Vector2.from_angle(i * TAU / 5.0 + _clock * 0.3 + e["id"]) * r * 0.5
		draw_circle(c + d, r * (0.62 + 0.1 * sin(i * 2.0 + e["id"])) + (5.0 if ink else 0.0), Ink.INK if ink else base, true, -1.0, true)
		if not ink and i % 2:
			draw_arc(c + d * 0.7, r * 0.3, -2.6, -0.9, 8, Color("a89a84") if not hot else Color("f0c04a"), 4.0, true)


func _text(text: String, at: Vector2, size: int, color: Color) -> void:
	var start := at - Vector2(300, 0)
	draw_string_outline(_font, start, text, HORIZONTAL_ALIGNMENT_CENTER, 600, size, 7, Color(Ink.INK, color.a))
	draw_string(_font, start, text, HORIZONTAL_ALIGNMENT_CENTER, 600, size, color)
