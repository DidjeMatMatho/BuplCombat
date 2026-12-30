extends RefCounted
## Base de la simulation : joueurs, plateformes, déplacements et collisions.
## Aucun nœud ni affichage. Les pouvoirs sont ajoutés par sim.gd.

const Abilities = preload("res://game/abilities.gd")
const Maps = preload("res://game/maps.gd")

const DT := 1.0 / 60.0
const WORLD := Vector2(1920, 1080)
const START_DELAY := 2.0        ## Personne ne bouge pendant ce compte à rebours.
const WATER_START := 1010.0
const SUDDEN_DEATH := 45.0      ## L'eau commence à monter (en secondes).
const WATER_SPEED := 22.0

const PLAYER_RADIUS := 24.0
const GRAVITY := 1700.0
const WALK_SPEED := 340.0
const AIR_SPEED := 400.0
const AIR_ACCEL := 2000.0
const JUMP_SPEED := 860.0
const CAST_BUFFER := 0.12       ## Un appui un peu trop tôt n'est pas perdu.
const BLAME_TIME := 4.0         ## Une chute est attribuée au dernier qui a poussé.

const BTN_JUMP := 1             ## Les pouvoirs occupent les bits 1 à 3, les émotes 4 à 7.

enum Mod { NONE, MOON, TURBO, GIANTS, MINIS, BOULDERS, TIDE, NIGHT }

const MODS: Array[Dictionary] = [
	{"name": "", "desc": ""},
	{"name": "Pas de gravité", "desc": "ou presque"},
	{"name": "Turbo", "desc": "les pouvoirs rechargent deux fois plus vite"},
	{"name": "Géants", "desc": "vous avez trop mangé"},
	{"name": "Minus", "desc": "il va falloir viser"},
	{"name": "Chute de pierres", "desc": "regarde en l'air"},
	{"name": "Grande marée", "desc": "l'eau monte tout de suite"},
	{"name": "Panne de courant", "desc": "on n'y voit rien"},
]


class Platform:
	var id := 0
	var home := Vector2.ZERO
	var pos := Vector2.ZERO
	var prev := Vector2.ZERO
	var vel := Vector2.ZERO
	var half := 100.0
	var radius := 30.0
	var home_angle := 0.0
	var tilt := 0.0             ## Bascule passagère, rappelée vers zéro.
	var tilt_v := 0.0
	var angle := 0.0
	var prev_angle := 0.0
	var spin := 0.0
	var sway := Vector2.ZERO
	var period := 1.0
	var scale := 1.0
	var target_scale := 1.0
	var made_by := 0            ## Joueur créateur, 0 pour le décor.
	var shake_t := 0.0          ## Tremble avant de disparaître (éclipse).
	var gone_t := 0.0
	var dead := false

	func rad() -> float:
		return radius * scale

	func solid() -> bool:
		return gone_t <= 0.0 and not dead

	## Point le plus proche sur l'axe central de la capsule.
	func axis_point(p: Vector2) -> Vector2:
		var dir := Vector2.from_angle(angle)
		var h := half * scale
		return pos + dir * clampf((p - pos).dot(dir), -h, h)

	func normal_at(p: Vector2) -> Vector2:
		var d := p - axis_point(p)
		return d.normalized() if d.length_squared() > 0.01 else Vector2.UP

	## Distance entre p et la surface (négative à l'intérieur).
	func distance(p: Vector2) -> float:
		return p.distance_to(axis_point(p)) - rad()

	## Déplace un point accroché à la plateforme comme elle vient de bouger.
	func carry(p: Vector2) -> Vector2:
		return pos + (p - prev).rotated(angle - prev_angle)

	func snap(p: Vector2, gap: float) -> Vector2:
		return axis_point(p) + normal_at(p) * (rad() + gap)

	## Choc à un endroit précis : la plateforme recule et bascule.
	func push(at: Vector2, impulse: Vector2) -> void:
		vel += impulse
		var h := half * scale
		tilt_v += (at - pos).cross(impulse) * 0.35 / (h * h * 0.5 + rad() * rad() * 2.0 + 4000.0)
		tilt_v = clampf(tilt_v, -4.0, 4.0)

	func shift_home(by: Vector2) -> void:
		home = (home + by).clamp(Vector2(90, 110), Vector2(1830, 930))


class Player:
	var id := 0
	var owner_id := 0           ## Différent de id pour un clone.
	var abilities: Array[int] = []
	var cooldowns: Array[float] = [0.0, 0.0, 0.0]
	var casts: Array[float] = [0.0, 0.0, 0.0]
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var normal := Vector2.UP
	var plat: Platform = null
	var alive := true
	var scale := 1.0
	var target_scale := 1.0
	var aim := 0.0
	var move := Vector2.ZERO
	var buttons := 0
	var jump_buffer := 0.0
	var walk_ref := Vector2.ZERO
	var walk_sign := 0.0
	var life := INF             ## Fini pour les clones.
	var shield_t := 0.0
	var invisible_t := 0.0
	var gone_t := 0.0           ## Éclipsé : ni visible, ni touchable.
	var hit_by := 0
	var hit_t := 0.0
	# Pouvoir en cours (-1 : aucun)
	var act := -1
	var act_slot := 0
	var act_t := 0.0
	var phase := 0
	var charge := 0.0
	var dir := Vector2.RIGHT
	var point := Vector2.ZERO   ## Extrémité du rayon.
	var held: Entity = null     ## Objet porté, ou missile piloté.
	var hook: Entity = null
	var rope := 0.0

	func radius() -> float:
		return PLAYER_RADIUS * scale

	func is_clone() -> bool:
		return id != owner_id

	func present() -> bool:
		return alive and gone_t <= 0.0

	func is_protected() -> bool:
		return shield_t > 0.0 or gone_t > 0.0 or act == Abilities.ROCK or act == Abilities.PLATFORM


class Entity:
	var id := 0
	var kind := 0
	var owner := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var radius := 8.0
	var power := 1.0            ## Multiplicateur de taille (agrandir, rétrécir).
	var age := 0.0
	var phase := 0
	var timer := 0.0
	var mass := 0.0
	var link := 0               ## Bobine jumelle.
	var plat: Platform = null
	var victim: Player = null
	var holder: Player = null
	var gone_t := 0.0
	var dead := false

	func active() -> bool:
		return not dead and gone_t <= 0.0


var time := 0.0
var water := WATER_START
var map_index := 0
var mod := Mod.NONE
var gravity := GRAVITY
var cd_rate := 1.0
var freeze_t := 0.0             ## Arrêt du temps en cours.
var freeze_owner := 0
var players: Array[Player] = []
var platforms: Array[Platform] = []
var entities: Array[Entity] = []
var events: Array = []          ## [nom, position, valeur], vidé par l'hôte à chaque tick.
var kills := {}                 ## id -> éliminations de la manche
var _next_id := 1
var _flood_at := SUDDEN_DEATH


## roster : liste de {"id": int, "abilities": Array[int]}
func setup(map_id: int, roster: Array, modifier := Mod.NONE) -> void:
	map_index = map_id
	mod = modifier
	gravity = GRAVITY * float(Maps.LIST[map_id].get("gravity", 1.0))
	if mod == Mod.MOON:
		gravity *= 0.5
	elif mod == Mod.TURBO:
		cd_rate = 2.0
	elif mod == Mod.TIDE:
		_flood_at = START_DELAY + 3.0
	for d: Dictionary in Maps.LIST[map_id]["platforms"]:
		var pl := _add_platform(Vector2(d["x"], d["y"]), d["h"], d["r"], deg_to_rad(d.get("a", 0)))
		pl.sway = d.get("sway", Vector2.ZERO)
		pl.period = d.get("period", 1.0)
		pl.spin = d.get("spin", 0.0)
	var spots := _spawn_spots(roster.size())
	for i in roster.size():
		var p := Player.new()
		p.id = roster[i]["id"]
		p.owner_id = p.id
		p.abilities = Abilities.roll(roster[i]["abilities"])
		for s in Abilities.SLOTS:
			if p.abilities[s] == Abilities.INVISIBLE:
				p.cooldowns[s] = 2.0
		p.pos = spots[i]
		p.shield_t = START_DELAY + 0.5
		if mod == Mod.GIANTS:
			p.target_scale = 1.7
		elif mod == Mod.MINIS:
			p.target_scale = 0.6
		players.append(p)
		_land_if_touching(p, true)


## Les clones ne comptent pas : seul l'original gagne ou perd.
func alive_players() -> Array[Player]:
	return players.filter(func(p: Player) -> bool: return p.alive and not p.is_clone())


func get_player(id: int) -> Player:
	for p in players:
		if p.id == id:
			return p
	return null


func remove_player(id: int) -> void:
	for p in players:
		if p.owner_id == id and p.alive:
			_drop_act(p)
			p.alive = false
			_event("death", p.pos, p.owner_id)


func is_frozen(owner: int) -> bool:
	return freeze_t > 0.0 and owner != freeze_owner


## inputs : id -> {"move": Vector2, "aim": float, "buttons": int}
func step(inputs: Dictionary) -> void:
	if freeze_t > 0.0:
		freeze_t -= DT
		if freeze_t <= 0.0:
			_event("unfreeze", Vector2.ZERO, freeze_owner)
		for pl in platforms:
			pl.prev = pl.pos
			pl.prev_angle = pl.angle
	else:
		time += DT
		if time > _flood_at:
			if time - DT <= _flood_at:
				_event("flood", Vector2.ZERO, 0)
			water -= WATER_SPEED * DT * (0.6 if mod == Mod.TIDE else 1.0)
		_step_platforms()
		_step_modifier()
	for p: Player in players.duplicate():
		if p.alive and not is_frozen(p.owner_id):
			_step_player(p, inputs.get(p.owner_id, {}))
	_collide_players()
	for e: Entity in entities.duplicate():
		if e.dead:
			continue
		# Pendant l'arrêt du temps, un projectile part puis se fige dans les airs.
		if freeze_t > 0.0 and (is_frozen(e.owner) or not _moves_frozen(e)):
			continue
		_step_entity(e)
	entities = entities.filter(func(e: Entity) -> bool: return not e.dead)
	for p in players:
		if p.alive and (p.pos.y > water or p.pos.x < -160 or p.pos.x > WORLD.x + 160):
			if p.pos.y > water:
				_event("splash", Vector2(p.pos.x, water), 0)
			kill(p, p.hit_by if p.hit_t > 0.0 else 0, -1, true)
	players = players.filter(func(p: Player) -> bool: return p.alive or not p.is_clone())


## by : responsable (0 : personne). cause : pouvoir, -1 pour l'eau.
## force : tue même un joueur protégé (eau, trou noir).
func kill(p: Player, by := 0, cause := -1, force := false) -> void:
	if not p.alive or (p.is_protected() and not force):
		return
	_drop_act(p)
	if p.hook:
		p.hook.dead = true
		p.hook = null
	if p.is_clone():
		p.alive = false
		_event("pop", p.pos, p.owner_id)
		return
	_event("death", p.pos, p.id)
	var totem := _find_totem(p.id)
	if totem:
		totem.dead = true
		p.pos = totem.pos
		p.vel = Vector2.ZERO
		p.plat = null
		p.gone_t = 0.0
		p.hit_t = 0.0
		p.shield_t = 1.2
		for i in Abilities.SLOTS:
			if p.abilities[i] == Abilities.REVIVE:
				p.cooldowns[i] = Abilities.LIST[Abilities.REVIVE]["cd"]
		_event("revive", p.pos, p.id)
		return
	p.alive = false
	_event("kill", p.pos, [p.id, by, cause])
	if by != 0 and by != p.id:
		kills[by] = kills.get(by, 0) + 1
	for c in players:
		if c.owner_id == p.id and c.alive:
			kill(c, 0, -1, true)


# --- À compléter par sim.gd --------------------------------------------------

func _step_player(_p: Player, _input: Dictionary) -> void: pass
func _step_entity(_e: Entity) -> void: pass
func _step_modifier() -> void: pass
func _drop_act(_p: Player) -> void: pass
func _find_totem(_id: int) -> Entity: return null
func _is_lethal(_p: Player, _other: Player) -> bool: return false
func _moves_frozen(_e: Entity) -> bool: return true


# --- Plateformes -------------------------------------------------------------

func _add_platform(pos: Vector2, half: float, radius: float, angle := 0.0) -> Platform:
	var pl := Platform.new()
	pl.id = _new_id()
	pl.home = pos
	pl.pos = pos
	pl.prev = pos
	pl.half = half
	pl.radius = radius
	pl.home_angle = angle
	pl.angle = angle
	pl.prev_angle = angle
	platforms.append(pl)
	return pl


func _step_platforms() -> void:
	for pl in platforms:
		pl.prev = pl.pos
		pl.prev_angle = pl.angle
		# Ressort amorti : poussée par une explosion, elle revient à sa place.
		var goal := pl.home + pl.sway * sin(time * TAU / pl.period)
		pl.vel += ((goal - pl.pos) * 14.0 - pl.vel * 3.2) * DT
		pl.pos += pl.vel * DT
		pl.home_angle += pl.spin * DT
		pl.tilt_v += (-pl.tilt * 12.0 - pl.tilt_v * 3.0) * DT
		pl.tilt += pl.tilt_v * DT
		pl.angle = pl.home_angle + pl.tilt
		pl.scale = move_toward(pl.scale, pl.target_scale, DT * 1.5)
		if pl.shake_t > 0.0:
			pl.shake_t -= DT
			if pl.shake_t <= 0.0:
				pl.gone_t = 4.0
				_event("vanish", pl.pos, 1)
		elif pl.gone_t > 0.0:
			pl.gone_t -= DT
			if pl.gone_t <= 0.0:
				_event("vanish", pl.pos, 0)
	platforms = platforms.filter(func(pl: Platform) -> bool: return not pl.dead)


## Points de départ sur le dessus des plateformes, les plus éloignés possible.
func _spawn_spots(count: int) -> Array[Vector2]:
	var candidates: Array[Vector2] = []
	for pl in platforms:
		var dir := Vector2.from_angle(pl.angle)
		var steps := int(pl.half / 60.0)
		for i in range(-steps, steps + 1):
			var above := pl.pos + dir * (i * 60.0) + Vector2.UP * 400.0
			var spot := pl.snap(above, PLAYER_RADIUS)
			if not candidates.any(func(c: Vector2) -> bool: return c.distance_to(spot) < 45.0):
				candidates.append(spot)
	candidates.shuffle()
	var out: Array[Vector2] = [candidates[0]]
	while out.size() < count:
		var best := candidates[0]
		var best_d := -1.0
		for c in candidates:
			var d := INF
			for o in out:
				d = minf(d, c.distance_to(o))
			if d > best_d:
				best_d = d
				best = c
		out.append(best)
	out.shuffle()
	return out


# --- Déplacements ------------------------------------------------------------

## speed : vitesse signée le long de la surface.
func _move_ground(p: Player, speed: float, jump := true) -> void:
	var pl := p.plat
	p.pos = pl.carry(p.pos)
	p.normal = pl.normal_at(p.pos)
	var tangent := Vector2(-p.normal.y, p.normal.x)
	p.pos += tangent * speed * DT
	p.pos = pl.snap(p.pos, p.radius())
	p.normal = pl.normal_at(p.pos)
	p.vel = pl.vel
	if jump and p.jump_buffer > 0.0:
		p.jump_buffer = 0.0
		p.vel += p.normal * JUMP_SPEED + tangent * signf(speed) * maxf(absf(speed), WALK_SPEED) * 0.8
		p.plat = null
		pl.push(p.pos, -p.normal * 60.0 * p.scale)
		_event("jump", p.pos, 0)


## On peut faire le tour complet d'une plateforme : le sens choisi au départ est
## conservé tant que la direction demandée ne change pas franchement.
func _walk_direction(p: Player) -> float:
	if p.move.length() < 0.3:
		p.walk_ref = Vector2.ZERO
		p.walk_sign = 0.0
		return 0.0
	var tangent := Vector2(-p.normal.y, p.normal.x)
	var wanted := p.move.normalized()
	if p.walk_ref == Vector2.ZERO or wanted.dot(p.walk_ref) < 0.5:
		var along := wanted.dot(tangent)
		p.walk_sign = signf(along) if absf(along) > 0.15 else 0.0
		p.walk_ref = wanted if p.walk_sign != 0.0 else Vector2.ZERO
	return p.walk_sign


func _step_air(p: Player, control := 1.0, weight := 1.0) -> void:
	# Garder le saut enfoncé permet de monter plus haut.
	var floaty := p.vel.y < 0.0 and p.buttons & BTN_JUMP
	p.vel.y = minf(p.vel.y + gravity * weight * (0.8 if floaty else 1.25) * DT, 1300.0)
	var target := p.move.x * AIR_SPEED * control
	# Un joueur projeté plus vite que sa vitesse normale n'est freiné que doucement.
	var boosted := absf(p.vel.x) > AIR_SPEED or p.hook != null
	p.vel.x = move_toward(p.vel.x, target, AIR_ACCEL * (0.35 if boosted else 1.0) * DT)
	p.pos += p.vel * DT
	p.normal = p.normal.slerp(Vector2.UP, 0.15) if p.normal.dot(Vector2.UP) > -0.95 \
			else p.normal.rotated(0.2)
	_land_if_touching(p)


func _land_if_touching(p: Player, force := false) -> bool:
	for pl in platforms:
		if not pl.solid():
			continue
		var gap := pl.distance(p.pos) - p.radius()
		if gap > (6.0 if force else 0.0):
			continue
		var n := pl.normal_at(p.pos)
		if not force and gap > -6.0 and (p.vel - pl.vel).dot(n) > 0.0:
			continue
		if p.vel.length() > 500.0:
			_event("land", p.pos - n * p.radius(), 0)
		pl.push(p.pos, p.vel * 0.06 * p.scale)
		p.plat = pl
		p.normal = n
		p.pos = pl.snap(p.pos, p.radius())
		p.vel = Vector2.ZERO
		p.walk_ref = Vector2.ZERO
		return true
	return false


func _collide_players() -> void:
	for i in players.size():
		var a := players[i]
		if not a.present():
			continue
		for j in range(i + 1, players.size()):
			var b := players[j]
			if not b.present() or not a.present() or a.owner_id == b.owner_id:
				continue
			var diff := b.pos - a.pos
			var reach := a.radius() + b.radius()
			if diff.length_squared() >= reach * reach:
				continue
			# Évalué avant de tuer : deux dashs qui se croisent s'annulent… dans la mort.
			var a_kills := _is_lethal(a, b)
			var b_kills := _is_lethal(b, a)
			var a_cause := a.act
			var b_cause := b.act
			if a_kills:
				kill(b, a.owner_id, a_cause)
			if b_kills:
				kill(a, b.owner_id, b_cause)
			if a_kills or b_kills:
				continue
			var n := diff.normalized() if diff.length() > 0.1 else Vector2.RIGHT
			var push := reach - diff.length()
			var share := b.scale / (a.scale + b.scale)
			a.pos -= n * push * share
			b.pos += n * push * (1.0 - share)
			if not a.plat:
				a.vel -= n * 90.0 * share
			if not b.plat:
				b.vel += n * 90.0 * (1.0 - share)


## Projette un joueur en retenant qui l'a poussé.
func _shove(p: Player, vel: Vector2, by: int, replace := false) -> void:
	p.plat = null
	p.vel = vel if replace else p.vel + vel
	if by != 0 and by != p.owner_id:
		p.hit_by = by
		p.hit_t = BLAME_TIME


func nearest_enemy(pos: Vector2, owner: int) -> Player:
	var best: Player = null
	for p in players:
		if p.present() and p.owner_id != owner and p.invisible_t <= 0.0:
			if best == null or pos.distance_squared_to(p.pos) < pos.distance_squared_to(best.pos):
				best = p
	return best


func _event(name: String, pos: Vector2, value: Variant) -> void:
	events.append([name, pos, value])


func _new_id() -> int:
	_next_id += 1
	return _next_id
