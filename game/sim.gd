extends RefCounted
## Simulation complète d'une manche, sans aucun nœud ni affichage.
## Elle ne tourne que chez l'hôte ; les clients affichent des instantanés.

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
const DASH_SPEED := 1900.0
const DASH_TIME := 0.18
const ROCK_TIME := 2.2
const INVISIBLE_TIME := 4.0
const BLINK_RANGE := 380.0
const HOLE_RANGE := 430.0
const GUST_RANGE := 330.0

const BTN_JUMP := 1             ## Les pouvoirs occupent les bits 1, 2 et 3.

enum Kind { GRENADE, ARROW, HOLE, GROW, SHRINK, MINE, MISSILE, TOTEM }


class Platform:
	var id := 0
	var home := Vector2.ZERO
	var pos := Vector2.ZERO
	var prev := Vector2.ZERO
	var vel := Vector2.ZERO
	var half := 100.0
	var radius := 30.0
	var angle := 0.0
	var spin := 0.0
	var sway := Vector2.ZERO
	var period := 1.0
	var scale := 1.0
	var target_scale := 1.0
	var life := INF             ## Fini pour les plateformes créées par un pouvoir.
	var dead := false

	func rad() -> float:
		return radius * scale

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
		return pos + (p - prev).rotated(spin * DT)

	func snap(p: Vector2, gap: float) -> Vector2:
		return axis_point(p) + normal_at(p) * (rad() + gap)


class Player:
	var id := 0
	var abilities: Array[int] = []
	var cooldowns: Array[float] = [0.0, 0.0, 0.0]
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
	var dash_t := 0.0
	var dash_dir := Vector2.RIGHT
	var rock_t := 0.0
	var invisible_t := 0.0
	var shield_t := 0.0

	func radius() -> float:
		return PLAYER_RADIUS * scale

	func is_protected() -> bool:
		return rock_t > 0.0 or shield_t > 0.0


class Entity:
	var id := 0
	var kind := 0
	var owner := 0
	var pos := Vector2.ZERO
	var vel := Vector2.ZERO
	var radius := 8.0
	var age := 0.0
	var plat: Platform = null
	var dead := false


var time := 0.0
var water := WATER_START
var map_index := 0
var players: Array[Player] = []
var platforms: Array[Platform] = []
var entities: Array[Entity] = []
var events: Array = []          ## [nom, position, valeur], vidé par l'hôte à chaque tick.
var _next_id := 1


## roster : liste de {"id": int, "abilities": Array[int]}
func setup(map_id: int, roster: Array) -> void:
	map_index = map_id
	for d: Dictionary in Maps.LIST[map_id]["platforms"]:
		var pl := _add_platform(Vector2(d["x"], d["y"]), d["h"], d["r"])
		pl.angle = deg_to_rad(d.get("a", 0))
		pl.sway = d.get("sway", Vector2.ZERO)
		pl.period = d.get("period", 1.0)
		pl.spin = d.get("spin", 0.0)
	var spots := _spawn_spots(roster.size())
	for i in roster.size():
		var p := Player.new()
		p.id = roster[i]["id"]
		p.abilities.assign(roster[i]["abilities"])
		p.pos = spots[i]
		p.shield_t = START_DELAY + 0.5
		players.append(p)
		_land_if_touching(p, true)


func alive_players() -> Array[Player]:
	return players.filter(func(p: Player) -> bool: return p.alive)


func get_player(id: int) -> Player:
	for p in players:
		if p.id == id:
			return p
	return null


func remove_player(id: int) -> void:
	var p := get_player(id)
	if p and p.alive:
		p.alive = false
		_event("death", p.pos, p.id)


## inputs : id -> {"move": Vector2, "aim": float, "buttons": int}
func step(inputs: Dictionary) -> void:
	time += DT
	if time > SUDDEN_DEATH:
		if time - DT <= SUDDEN_DEATH:
			_event("flood", Vector2.ZERO, 0)
		water -= WATER_SPEED * DT
	_step_platforms()
	for p in players:
		if p.alive:
			_step_player(p, inputs.get(p.id, {}))
	_collide_players()
	for e: Entity in entities.duplicate():
		if not e.dead:
			_step_entity(e)
	entities = entities.filter(func(e: Entity) -> bool: return not e.dead)
	for p in players:
		if p.alive and (p.pos.y > water or p.pos.x < -160 or p.pos.x > WORLD.x + 160):
			if p.pos.y > water:
				_event("splash", Vector2(p.pos.x, water), 0)
			kill(p, true)


## force : tue même un joueur protégé (eau, trou noir).
func kill(p: Player, force := false) -> void:
	if not p.alive or (p.is_protected() and not force):
		return
	_event("death", p.pos, p.id)
	for e in entities:
		if e.kind == Kind.TOTEM and e.owner == p.id and not e.dead:
			e.dead = true
			p.pos = e.pos
			p.vel = Vector2.ZERO
			p.plat = null
			p.dash_t = 0.0
			p.rock_t = 0.0
			p.shield_t = 1.2
			_event("revive", p.pos, p.id)
			return
	p.alive = false


# --- Plateformes -------------------------------------------------------------

func _add_platform(pos: Vector2, half: float, radius: float) -> Platform:
	var pl := Platform.new()
	pl.id = _new_id()
	pl.home = pos
	pl.pos = pos
	pl.prev = pos
	pl.half = half
	pl.radius = radius
	platforms.append(pl)
	return pl


func _step_platforms() -> void:
	for pl in platforms:
		pl.prev = pl.pos
		# Ressort amorti : poussée par une explosion, elle revient à sa place.
		var goal := pl.home + pl.sway * sin(time * TAU / pl.period)
		pl.vel += ((goal - pl.pos) * 14.0 - pl.vel * 3.2) * DT
		pl.pos += pl.vel * DT
		pl.angle += pl.spin * DT
		pl.scale = move_toward(pl.scale, pl.target_scale, DT * 1.5)
		pl.life -= DT
		if pl.life <= 0.0:
			pl.dead = true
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


# --- Joueurs -----------------------------------------------------------------

func _step_player(p: Player, input: Dictionary) -> void:
	var pressed := 0
	if time >= START_DELAY:
		p.move = (input.get("move", Vector2.ZERO) as Vector2).limit_length(1.0)
		var buttons: int = input.get("buttons", 0)
		pressed = buttons & ~p.buttons
		p.buttons = buttons
	p.aim = input.get("aim", p.aim)
	for i in Abilities.SLOTS:
		p.cooldowns[i] = maxf(0.0, p.cooldowns[i] - DT)
	p.shield_t = maxf(0.0, p.shield_t - DT)
	p.invisible_t = maxf(0.0, p.invisible_t - DT)
	p.jump_buffer = 0.1 if pressed & BTN_JUMP else p.jump_buffer - DT
	p.scale = move_toward(p.scale, p.target_scale, DT * 3.0)
	if p.plat and p.plat.dead:
		p.plat = null

	if p.rock_t > 0.0:
		_step_rock(p)
		return
	if p.dash_t > 0.0:
		_step_dash(p)
		return
	for i in Abilities.SLOTS:
		if pressed & (2 << i) and p.cooldowns[i] <= 0.0:
			p.cooldowns[i] = Abilities.LIST[p.abilities[i]]["cd"]
			_use_ability(p, p.abilities[i])
	if p.rock_t > 0.0 or p.dash_t > 0.0:
		return
	if p.plat:
		_step_ground(p)
	else:
		_step_air(p)


func _step_ground(p: Player) -> void:
	var pl := p.plat
	p.pos = pl.carry(p.pos)
	p.normal = pl.normal_at(p.pos)
	var tangent := Vector2(-p.normal.y, p.normal.x)
	p.pos += tangent * _walk_direction(p, tangent) * WALK_SPEED * DT
	p.pos = pl.snap(p.pos, p.radius())
	p.normal = pl.normal_at(p.pos)
	p.vel = pl.vel
	if p.jump_buffer > 0.0:
		p.jump_buffer = 0.0
		p.vel += p.normal * JUMP_SPEED + tangent * p.walk_sign * WALK_SPEED * 0.8
		p.plat = null
		_event("jump", p.pos, 0)


## On peut faire le tour complet d'une plateforme : le sens choisi au départ est
## conservé tant que la direction demandée ne change pas franchement.
func _walk_direction(p: Player, tangent: Vector2) -> float:
	if p.move.length() < 0.3:
		p.walk_ref = Vector2.ZERO
		p.walk_sign = 0.0
		return 0.0
	var wanted := p.move.normalized()
	if p.walk_ref == Vector2.ZERO or wanted.dot(p.walk_ref) < 0.5:
		var along := wanted.dot(tangent)
		p.walk_sign = signf(along) if absf(along) > 0.15 else 0.0
		p.walk_ref = wanted if p.walk_sign != 0.0 else Vector2.ZERO
	return p.walk_sign


func _step_air(p: Player) -> void:
	# Garder le saut enfoncé permet de monter plus haut.
	var floaty := p.vel.y < 0.0 and p.buttons & BTN_JUMP
	p.vel.y = minf(p.vel.y + GRAVITY * (0.8 if floaty else 1.25) * DT, 1300.0)
	var target := p.move.x * AIR_SPEED
	# Un joueur projeté plus vite que sa vitesse normale n'est freiné que doucement.
	var boosted := absf(p.vel.x) > AIR_SPEED
	p.vel.x = move_toward(p.vel.x, target, AIR_ACCEL * (0.35 if boosted else 1.0) * DT)
	p.pos += p.vel * DT
	p.normal = p.normal.slerp(Vector2.UP, 0.15) if p.normal.dot(Vector2.UP) > -0.95 \
			else p.normal.rotated(0.2)
	_land_if_touching(p)


func _land_if_touching(p: Player, force := false) -> bool:
	for pl in platforms:
		var gap := pl.distance(p.pos) - p.radius()
		if gap > (6.0 if force else 0.0):
			continue
		var n := pl.normal_at(p.pos)
		if not force and gap > -6.0 and (p.vel - pl.vel).dot(n) > 0.0:
			continue
		pl.vel += p.vel * 0.06 * p.scale
		p.plat = pl
		p.normal = n
		p.pos = pl.snap(p.pos, p.radius())
		p.vel = Vector2.ZERO
		p.walk_ref = Vector2.ZERO
		return true
	return false


func _step_dash(p: Player) -> void:
	p.dash_t -= DT
	p.pos += p.dash_dir * DASH_SPEED * DT
	p.vel = p.dash_dir * 600.0
	if _land_if_touching(p):
		p.dash_t = 0.0


func _step_rock(p: Player) -> void:
	p.rock_t -= DT
	p.vel.y += GRAVITY * 1.8 * DT
	p.vel.x = move_toward(p.vel.x, p.move.x * 420.0, 500.0 * DT)
	p.vel = p.vel.limit_length(1500.0)
	p.pos += p.vel * DT
	for pl in platforms:
		if pl.distance(p.pos) < p.radius():
			var n := pl.normal_at(p.pos)
			var into := (p.vel - pl.vel).dot(n)
			p.pos = pl.snap(p.pos, p.radius())
			if into < 0.0:
				if into < -400.0:
					_event("thud", p.pos, 0)
				pl.vel += n * into * 0.25
				p.vel -= n * into * 1.2


func _collide_players() -> void:
	for i in players.size():
		for j in range(i + 1, players.size()):
			var a := players[i]
			var b := players[j]
			if not a.alive or not b.alive:
				continue
			var diff := b.pos - a.pos
			var reach := a.radius() + b.radius()
			if diff.length() >= reach:
				continue
			# Évalué avant de tuer : deux dashs qui se croisent s'annulent… dans la mort.
			var a_kills := _is_lethal(a, b)
			var b_kills := _is_lethal(b, a)
			if a_kills:
				kill(b)
			if b_kills:
				kill(a)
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


func _is_lethal(p: Player, other: Player) -> bool:
	return p.dash_t > 0.0 or (p.rock_t > 0.0 and (p.vel - other.vel).length() > 220.0)


# --- Pouvoirs ----------------------------------------------------------------

func _use_ability(p: Player, ability: int) -> void:
	var dir := Vector2.from_angle(p.aim)
	match ability:
		Abilities.DASH:
			if p.plat and dir.dot(p.normal) < 0.1:
				# Viser le sol fait raser la surface plutôt que s'y écraser.
				var tangent := Vector2(-p.normal.y, p.normal.x)
				dir = (tangent * (1.0 if dir.dot(tangent) >= 0.0 else -1.0) + p.normal * 0.12).normalized()
			p.dash_dir = dir
			p.dash_t = DASH_TIME
			p.plat = null
			_event("dash", p.pos, p.id)
		Abilities.GRENADE:
			_shoot(p, Kind.GRENADE, dir * 850.0 + p.vel * 0.3, 11.0)
		Abilities.ARROW:
			_shoot(p, Kind.ARROW, dir * 1450.0, 7.0)
		Abilities.ROCK:
			p.rock_t = ROCK_TIME
			p.plat = null
			_event("rock", p.pos, p.id)
		Abilities.BLACK_HOLE:
			_shoot(p, Kind.HOLE, dir * 520.0, 26.0)
		Abilities.BLINK:
			_event("blink", p.pos, p.id)
			p.pos += dir * BLINK_RANGE
			p.plat = null
			p.vel = dir * 150.0
			_land_if_touching(p)
			_event("blink", p.pos, p.id)
		Abilities.GROW:
			_shoot(p, Kind.GROW, dir * 1100.0, 12.0)
		Abilities.SHRINK:
			_shoot(p, Kind.SHRINK, dir * 1100.0, 12.0)
		Abilities.MINE:
			_shoot(p, Kind.MINE, dir * 600.0, 12.0)
		Abilities.INVISIBLE:
			p.invisible_t = INVISIBLE_TIME
			_event("blink", p.pos, p.id)
		Abilities.GUST:
			_gust(p)
		Abilities.MISSILE:
			_shoot(p, Kind.MISSILE, dir * 520.0, 11.0)
		Abilities.PLATFORM:
			var pl := _add_platform(p.pos + dir * 150.0, 70.0, 22.0)
			pl.life = 8.0
			pl.scale = 0.2
			_event("place", pl.pos, 0)
		Abilities.REVIVE:
			for e in entities:
				if e.kind == Kind.TOTEM and e.owner == p.id:
					e.dead = true
			var totem := _add_entity(Kind.TOTEM, p.id, p.pos, 14.0)
			totem.plat = p.plat
			_event("place", p.pos, 0)


func _shoot(p: Player, kind: int, vel: Vector2, radius: float) -> void:
	var dir := vel.normalized()
	var e := _add_entity(kind, p.id, p.pos + dir * (p.radius() + radius * 0.5), radius)
	e.vel = vel
	_event("shoot", e.pos, kind)


func _gust(p: Player) -> void:
	_event("gust", p.pos, 0)
	for o in players:
		var d := o.pos - p.pos
		if o != p and o.alive and d.length() < GUST_RANGE:
			o.plat = null
			o.dash_t = 0.0
			o.vel = d.normalized() * 1000.0 + Vector2.UP * 250.0
	for e in entities:
		var d := e.pos - p.pos
		if d.length() < GUST_RANGE and e.kind != Kind.TOTEM:
			e.plat = null
			e.vel = d.normalized() * maxf(900.0, e.vel.length())
	for pl in platforms:
		if pl != p.plat and pl.distance(p.pos) < GUST_RANGE:
			pl.vel += (pl.pos - p.pos).normalized() * 350.0


func _explode(pos: Vector2, radius: float) -> void:
	_event("explosion", pos, radius)
	for p in players:
		if not p.alive:
			continue
		var d := p.pos - pos
		if d.length() < radius + p.radius() * 0.7:
			kill(p)
		if p.alive and d.length() < radius * 2.0:
			p.plat = null
			p.vel += d.normalized() * 650.0
	for pl in platforms:
		if pl.distance(pos) < radius:
			pl.vel += (pl.pos - pos).normalized() * 420.0
	for e in entities:
		if e.dead or e.pos.distance_to(pos) > radius + e.radius:
			continue
		if e.kind == Kind.TOTEM:
			e.dead = true
		elif e.kind == Kind.MINE or e.kind == Kind.GRENADE:
			e.dead = true
			_explode(e.pos, 115.0)


# --- Projectiles et objets ---------------------------------------------------

func _add_entity(kind: int, owner: int, pos: Vector2, radius: float) -> Entity:
	var e := Entity.new()
	e.id = _new_id()
	e.kind = kind
	e.owner = owner
	e.pos = pos
	e.radius = radius
	entities.append(e)
	return e


func _step_entity(e: Entity) -> void:
	e.age += DT
	if e.plat and e.plat.dead:
		e.plat = null
	match e.kind:
		Kind.GRENADE:
			e.vel.y += 1300.0 * DT
			e.pos += e.vel * DT
			var pl := _platform_hit(e)
			if pl:
				var n := pl.normal_at(e.pos)
				e.pos = pl.snap(e.pos, e.radius)
				var into := (e.vel - pl.vel).dot(n)
				if into < 0.0:
					e.vel -= n * into * 1.5
					e.vel *= 0.92
			if e.age > 1.6:
				e.dead = true
				_explode(e.pos, 130.0)
		Kind.ARROW:
			e.vel.y += 550.0 * DT
			e.pos += e.vel * DT
			var victim := _player_hit(e)
			if victim:
				e.dead = true
				kill(victim)
			else:
				var pl := _platform_hit(e)
				if pl:
					e.dead = true
					pl.vel += e.vel * 0.06
					_event("hit", e.pos, 0)
		Kind.GROW, Kind.SHRINK:
			e.pos += e.vel * DT
			var factor := 1.45 if e.kind == Kind.GROW else 0.65
			var target := _player_hit(e)
			var pl := _platform_hit(e)
			if target:
				e.dead = true
				target.target_scale = clampf(target.target_scale * factor, 0.5, 2.4)
			elif pl:
				e.dead = true
				pl.target_scale = clampf(pl.target_scale * factor, 0.4, 1.9)
			if e.dead:
				_event("resize", e.pos, e.kind)
		Kind.MISSILE:
			var prey := _nearest_enemy(e.pos, e.owner)
			if prey:
				var turn := angle_difference(e.vel.angle(), (prey.pos - e.pos).angle())
				e.vel = e.vel.rotated(clampf(turn, -3.2 * DT, 3.2 * DT))
			e.pos += e.vel * DT
			if _player_hit(e) or _platform_hit(e) or e.age > 4.5:
				e.dead = true
				_explode(e.pos, 95.0)
		Kind.MINE:
			_step_sticky(e, 1500.0)
			if e.age > 1.0:
				for p in players:
					if p.alive and p.pos.distance_to(e.pos) < 60.0 + p.radius():
						e.dead = true
						_explode(e.pos, 115.0)
						break
		Kind.TOTEM:
			_step_sticky(e, 1500.0)
		Kind.HOLE:
			_step_hole(e)
	if e.pos.y > water + 30.0 or e.pos.x < -400.0 or e.pos.x > WORLD.x + 400.0 or e.pos.y < -1500.0:
		e.dead = true


func _step_sticky(e: Entity, gravity: float) -> void:
	if e.plat:
		e.pos = e.plat.snap(e.plat.carry(e.pos), e.radius * 0.6)
		return
	e.vel.y += gravity * DT
	e.pos += e.vel * DT
	e.plat = _platform_hit(e)
	if e.plat:
		e.vel = Vector2.ZERO


func _step_hole(e: Entity) -> void:
	e.vel *= 0.97
	e.pos += e.vel * DT
	if e.age > 5.5:
		e.dead = true
		return
	if e.age < 0.7:
		return
	for p in players:
		if not p.alive:
			continue
		var d := e.pos - p.pos
		if d.length() < e.radius + p.radius() * 0.4:
			kill(p, true)
		elif d.length() < HOLE_RANGE and p.dash_t <= 0.0:
			if p.plat and d.length() < 190.0:
				p.plat = null
			if not p.plat:
				p.vel += d.normalized() * lerpf(3600.0, 700.0, d.length() / HOLE_RANGE) * DT
	for o in entities:
		var d := e.pos - o.pos
		if o != e and not o.dead and o.kind != Kind.HOLE and not o.plat and d.length() < HOLE_RANGE:
			o.vel += d.normalized() * 3000.0 * DT
			if d.length() < e.radius:
				o.dead = true
	for pl in platforms:
		if pl.distance(e.pos) < HOLE_RANGE * 0.6:
			pl.vel += (e.pos - pl.pos).normalized() * 500.0 * DT


func _platform_hit(e: Entity) -> Platform:
	for pl in platforms:
		if pl.distance(e.pos) < e.radius:
			return pl
	return null


## Le tireur est épargné juste après le tir, plus ensuite.
func _player_hit(e: Entity) -> Player:
	for p in players:
		if p.alive and (p.id != e.owner or e.age > 0.3) \
				and p.pos.distance_to(e.pos) < p.radius() + e.radius:
			return p
	return null


func _nearest_enemy(pos: Vector2, id: int) -> Player:
	var best: Player = null
	for p in players:
		if p.alive and p.id != id and p.invisible_t <= 0.0:
			if best == null or pos.distance_to(p.pos) < pos.distance_to(best.pos):
				best = p
	return best


func _event(name: String, pos: Vector2, value: Variant) -> void:
	events.append([name, pos, value])


func _new_id() -> int:
	_next_id += 1
	return _next_id
