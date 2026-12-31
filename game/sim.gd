extends "res://game/world.gd"
## Simulation complète d'une manche : les pouvoirs et leurs objets.
## Elle ne tourne que chez l'hôte ; les clients affichent des instantanés.

const DASH_SPEED := 1900.0
const DASH_TIME := 0.18
const ROCK_TIME := 2.5
const INVISIBLE_TIME := 5.0
const GUST_RANGE := 330.0
const SHOCK_RANGE := 260.0
const HOLE_RANGE := 430.0
const RAY_RANGE := 1500.0
const FREEZE_CHARGE := 9.0
const FREEZE_TIME := 11.5
const BEAM_WINDUP := 0.5
const BEAM_TIME := 5.0
const MAGNET_RANGE := 720.0
const COIL_ARM := 0.7
const ENGINE_TIME := 5.5
const MINE_ARM := 2.0
const MINE_RANGE := 95.0
const MAX_PLATFORMS := 5        ## Par joueur.
const MAX_ENTITIES := 160
const FUSE := 3.0               ## La mèche brûle dès que la grenade est en main.
const SMOKE_TIME := 26.0
const MAX_CLOUDS := 27          ## Par joueur, soit trois fumigènes.
const HOLE_MASS := 15.0
const MAX_ALL_PLATFORMS := 40
const BUILD_SPEED := 190.0
const BUILD_TIME := 4.0
const BUILD_AREA := 100000.0
const BUILD_SIDE := 640.0

enum Kind {
	GRENADE, ARROW, HOLE, MINE, MISSILE, TOTEM, ENGINE,
	SPIKE, SMOKE, CLOUD, BOULDER, COIL, MARKER, HOOK,
}

## Ce qu'on peut ramasser à la main ou à l'aimant.
const LOOSE: Array[int] = [Kind.GRENADE, Kind.ARROW, Kind.MINE, Kind.MISSILE, Kind.SMOKE, Kind.BOULDER]
const FIXED: Array[int] = [Kind.TOTEM, Kind.ENGINE, Kind.SPIKE, Kind.COIL, Kind.MARKER, Kind.HOOK]

var _boulder_t := 0.0


## Longueur d'une pique selon son âge : annonce, jaillit, puis rentre.
static func spike_length(age: float) -> float:
	return 135.0 * clampf((age - 0.22) / 0.08, 0.0, 1.0) * clampf((1.15 - age) / 0.2, 0.0, 1.0)


# --- Joueurs -----------------------------------------------------------------

func _step_player(p: Player, input: Dictionary) -> void:
	var pressed := 0
	if time >= START_DELAY:
		p.move = (input.get("move", Vector2.ZERO) as Vector2).limit_length(1.0)
		var buttons: int = input.get("buttons", 0)
		pressed = buttons & ~p.buttons
		p.buttons = buttons
		if pressed >> 4 and not p.is_clone():
			for i in 4:
				if pressed & (16 << i):
					_event("emote", p.pos, [p.id, i], p)
	p.aim = input.get("aim", p.aim)
	p.reach = input.get("reach", p.reach)
	p.life -= DT
	if p.life <= 0.0:
		kill(p, 0, -1, true)
		return
	p.shield_t = maxf(0.0, p.shield_t - DT)
	p.hit_t = maxf(0.0, p.hit_t - DT)
	p.jump_buffer = 0.1 if pressed & BTN_JUMP else p.jump_buffer - DT
	p.scale = move_toward(p.scale, p.target_scale, DT * 3.0 * maxf(1.0, p.scale))
	if p.gone_t > 0.0:
		p.gone_t -= DT
		if p.gone_t <= 0.0:
			_event("vanish", p.pos, 0)
		return
	if p.plat and not p.plat.solid():
		p.plat = null
	if not p.is_clone():
		_step_slots(p, pressed)
	_step_rope(p, pressed)
	if p.act >= 0 and _step_act(p):
		return
	var slow := _slowness(p)
	if p.is_clone():
		# Le clone est cloué sur place quand l'original ne peut pas bouger.
		slow = minf(slow, _slowness(get_player(p.owner_id)))
	if p.plat:
		_move_ground(p, _walk_direction(p) * WALK_SPEED * slow, slow > 0.3)
	else:
		_step_air(p, 0.0 if p.is_clone() and slow == 0.0 else maxf(slow, 0.4))
	_hold_rope(p)


## Les recharges n'avancent pas pendant l'utilisation d'un pouvoir.
func _step_slots(p: Player, pressed: int) -> void:
	p.invisible_t = maxf(0.0, p.invisible_t - DT)
	for i in Abilities.SLOTS:
		var a := p.abilities[i]
		if p.act < 0 and not (a == Abilities.INVISIBLE and p.invisible_t > 0.0) \
				and not (a == Abilities.TIME_STOP and freeze_t > 0.0):
			p.cooldowns[i] = maxf(0.0, p.cooldowns[i] - DT * cd_rate)
		p.casts[i] = CAST_BUFFER if pressed & (2 << i) else p.casts[i] - DT
	if p.act >= 0:
		return
	for i in Abilities.SLOTS:
		var a := p.abilities[i]
		if p.casts[i] <= 0.0 or p.cooldowns[i] > 0.0 or (Abilities.needs_ground(a) and not p.plat):
			continue
		p.casts[i] = 0.0
		p.cooldowns[i] = Abilities.LIST[a]["cd"]
		p.act_slot = i
		_begin(p, a)
		return


func _slowness(p: Player) -> float:
	if p.gone_t > 0.0:
		return 0.0
	if Abilities.AIMED.has(p.act):
		return 0.5
	match p.act:
		Abilities.MISSILE, Abilities.MAGNET: return 0.4
		Abilities.THROW: return 0.7
		Abilities.BEAM, Abilities.PUSH, Abilities.TIME_STOP, Abilities.PLATFORM: return 0.0
	return 1.0


func _is_lethal(p: Player, other: Player) -> bool:
	match p.act:
		Abilities.DASH: return true
		Abilities.ROCK: return (p.vel - other.vel).length() > 220.0
		Abilities.ROLL, Abilities.METEOR: return p.phase == 1
		Abilities.DRILL: return true
	return false


func _digs(p: Player) -> bool:
	return p.act == Abilities.DRILL


## Une fois tirés, les projectiles se figent dans les airs avec le reste.
func _moves_frozen(e: Entity) -> bool:
	return e.age < 0.12 or e.holder != null or e.kind == Kind.HOOK or e.kind == Kind.SPIKE \
			or (e.kind == Kind.MISSILE and e.phase == 0)


func _drop_act(p: Player) -> void:
	if p.held:
		if p.held.holder == p:
			p.held.holder = null
		if p.held.kind == Kind.MISSILE:
			p.held.phase = 1
		elif p.act == Abilities.GRENADE:
			p.held.vel = p.vel * 0.5
		p.held = null
	if p.built:
		p.built.building = false
		p.built = null
	p.act = -1
	p.phase = 0
	p.charge = 0.0


func _start_act(p: Player, ability: int) -> void:
	p.act = ability
	p.act_t = 0.0
	p.phase = 0
	p.charge = 0.0


# --- Déclenchement -----------------------------------------------------------

func _begin(p: Player, ability: int) -> void:
	var dir := Vector2.from_angle(p.aim)
	match ability:
		Abilities.DASH:
			if p.plat and dir.dot(p.normal) < 0.1:
				# Viser le sol fait raser la surface plutôt que s'y écraser.
				var tangent := Vector2(-p.normal.y, p.normal.x)
				dir = (tangent * (1.0 if dir.dot(tangent) >= 0.0 else -1.0) + p.normal * 0.12).normalized()
			_start_act(p, ability)
			p.dir = dir
			p.plat = null
			_event("dash", p.pos, p.owner_id)
		Abilities.ROCK:
			_start_act(p, ability)
			p.plat = null
			_event("rock", p.pos, p.id, p)
		Abilities.METEOR:
			_start_act(p, ability)
			p.plat = null
			_event("rise", p.pos, p.id)
		Abilities.DRILL:
			_start_act(p, ability)
			p.vel = dir * 760.0
			p.plat = null
			_event("drill", p.pos, p.id)
		Abilities.PLATFORM:
			_start_act(p, ability)
			_start_build(p)
		Abilities.GRENADE:
			_start_act(p, ability)
			p.held = _add_entity(Kind.GRENADE, p.owner_id, p.pos, 11.0)
			p.held.holder = p
			_hold_out(p, dir)
		Abilities.BEAM:
			_start_act(p, ability)
			p.dir = dir
			p.point = p.pos
			_event("charge", p.pos, p.id, p)
		Abilities.THROW:
			_start_act(p, ability)
			_grab(p)
		Abilities.MISSILE:
			_start_act(p, ability)
			p.held = _shoot(p, Kind.MISSILE, dir * 420.0, 11.0)
		Abilities.TIME_STOP:
			_start_act(p, ability)
			_event("charge", p.pos, p.id, p)
		Abilities.GUST:
			_gust(p)
		Abilities.BLACK_HOLE:
			var hole := _shoot(p, Kind.HOLE, dir * 520.0, 26.0)
			hole.mass = HOLE_MASS
			p.cooldowns[p.act_slot] = INF
		Abilities.INVISIBLE:
			p.invisible_t = INVISIBLE_TIME
			_event("vanish", p.pos, 1)
		Abilities.REVIVE:
			_limit(p.id, Kind.TOTEM, p.abilities.count(Abilities.REVIVE))
			_attach(p, Kind.TOTEM, p.pos, 14.0)
		Abilities.ENGINE:
			_limit(p.id, Kind.ENGINE, 4)
			_attach(p, Kind.ENGINE, p.pos, 16.0)
		Abilities.TESLA:
			_place_coil(p)
		Abilities.SPIKE:
			_place_spike(p)
		Abilities.MINE:
			_shoot(p, Kind.MINE, (dir * 0.7 + Vector2.UP * 0.8) * 270.0, 14.0)
		Abilities.TELEPORT:
			_teleport(p)
		Abilities.GRAPPLE:
			if p.hook == null:
				p.hook = _shoot(p, Kind.HOOK, dir * 1350.0, 7.0)
				p.hook_slot = p.act_slot
			p.cooldowns[p.act_slot] = 0.0
		_:
			# Visée, roulade, poussée, aimant : tout se passe pendant le maintien.
			_start_act(p, ability)


# --- Pendant l'utilisation ---------------------------------------------------

## Renvoie true si le pouvoir a déjà déplacé le joueur.
func _step_act(p: Player) -> bool:
	p.act_t += DT
	var holding := p.buttons & (2 << p.act_slot) != 0
	var dir := Vector2.from_angle(p.aim)
	if Abilities.AIMED.has(p.act):
		p.charge = minf(1.0, p.act_t / 0.8)
		if p.act == Abilities.GRENADE:
			if p.held == null or p.held.dead or p.held.holder != p:
				_drop_act(p)
			elif not holding:
				_launch_held(p, dir * lerpf(480.0, 1350.0, p.charge) + p.vel * 0.3)
			else:
				_hold_out(p, dir)
			return false
		if not holding:
			var ability := p.act
			var charge := p.charge
			_drop_act(p)
			_release(p, ability, dir, charge)
		return false
	match p.act:
		Abilities.DASH:
			p.pos += p.dir * DASH_SPEED * DT
			p.vel = p.dir * 600.0
			if _land_if_touching(p) or p.act_t >= DASH_TIME:
				_drop_act(p)
			return true
		Abilities.ROCK:
			_step_rock(p)
			return true
		Abilities.ROLL:
			return _step_roll(p, holding, dir)
		Abilities.METEOR:
			_step_meteor(p, holding, dir)
			return true
		Abilities.DRILL:
			_step_drill(p, holding, dir)
			return true
		Abilities.PLATFORM:
			_step_build(p, holding, dir)
			return true
		Abilities.MISSILE:
			var m := p.held
			if m == null or m.dead or not holding or m.holder:
				_drop_act(p)
			else:
				var turn := angle_difference(m.vel.angle(), p.aim)
				m.vel = m.vel.rotated(clampf(turn, -5.5 * DT, 5.5 * DT)).normalized() * 520.0
		Abilities.TIME_STOP:
			p.charge = p.act_t / FREEZE_CHARGE
			if not holding:
				p.cooldowns[p.act_slot] = 0.0
				_drop_act(p)
				_event("fizzle", p.pos, 0)
			elif p.charge >= 1.0:
				_drop_act(p)
				freeze_t = FREEZE_TIME
				freeze_owner = p.owner_id
				_event("freeze", p.pos, p.owner_id)
		Abilities.THROW:
			p.charge = minf(1.0, p.act_t / 0.8)
			if p.held == null or p.held.dead:
				_drop_act(p)
			elif not holding:
				_launch_held(p, dir * lerpf(520.0, 1250.0, p.charge))
			else:
				p.held.pos = p.pos + p.normal * (p.radius() + p.held.radius + 4.0)
		Abilities.MAGNET:
			_step_magnet(p, holding, dir)
		Abilities.PUSH:
			if not holding or not p.plat or p.act_t > 8.0:
				_drop_act(p)
			else:
				p.plat.blame(p.owner_id)
				p.plat.shift_home(p.move * 260.0 * DT)
				p.plat.vel += p.move * 500.0 * DT
		Abilities.BEAM:
			_step_beam(p, holding)
			if p.act >= 0 and not p.plat and p.phase == 0:
				# La charge le suspend en l'air.
				p.vel = Vector2.ZERO
				return true
			if p.act >= 0 and not p.plat:
				# Ensuite, le recul du rayon porte le tireur.
				p.vel -= p.dir * 1500.0 * DT
				p.vel = p.vel.limit_length(700.0)
				_step_air(p, 0.3, 0.45)
				return true
	return false


## Fin de visée : tir.
func _release(p: Player, ability: int, dir: Vector2, charge: float) -> void:
	match ability:
		Abilities.SMOKE:
			_shoot(p, Kind.SMOKE, dir * lerpf(480.0, 1200.0, charge) + p.vel * 0.3, 11.0)
		Abilities.BOW:
			_limit(p.id, Kind.ARROW, 12)
			_shoot(p, Kind.ARROW, dir * lerpf(1150.0, 1800.0, charge), 7.0)
		_:
			_fire_ray(p, ability, dir)


func _step_rock(p: Player) -> void:
	p.vel.y += gravity * 1.8 * DT
	p.vel.x = move_toward(p.vel.x, p.move.x * 420.0, 500.0 * DT)
	p.vel = p.vel.limit_length(1500.0)
	p.pos += p.vel * DT
	for pl in platforms:
		if pl.solid() and pl.distance(p.pos) < p.radius():
			var n := pl.normal_at(p.pos)
			var into := (p.vel - pl.vel).dot(n)
			p.pos = pl.snap(p.pos, p.radius())
			if into < 0.0:
				if into < -400.0:
					_event("thud", p.pos - n * p.radius(), 0)
				pl.push(p.pos, n * into * 0.25)
				p.vel -= n * into * 1.45
	if p.act_t >= ROCK_TIME:
		_drop_act(p)


func _step_roll(p: Player, holding: bool, dir: Vector2) -> bool:
	if p.phase == 0:
		p.charge = minf(1.0, p.act_t)
		if (not holding and p.charge < 1.0) or p.act_t > 10.0:
			if not p.plat:
				p.vel.y = minf(p.vel.y, -380.0)
			_drop_act(p)
			return false
		if not p.plat:
			return false
		var tangent := Vector2(-p.normal.y, p.normal.x)
		if p.move.length() > 0.3 or absf(p.dir.x) != 1.0 or p.act_t <= DT * 1.5:
			var want := p.move if p.move.length() > 0.3 else dir
			p.dir = Vector2(1.0 if want.dot(tangent) >= 0.0 else -1.0, 0.0)
		if not holding:
			p.phase = 1
			p.act_t = 0.0
			_event("dash", p.pos, p.owner_id)
		_move_ground(p, p.dir.x * lerpf(60.0, 460.0, p.charge))
		return true
	if p.act_t > 2.0:
		_drop_act(p)
		return false
	if p.plat:
		_move_ground(p, p.dir.x * 880.0)
	else:
		_step_air(p, 1.6)
	return true


func _step_meteor(p: Player, holding: bool, dir: Vector2) -> void:
	if p.phase == 0:
		p.charge = minf(1.0, p.act_t / 2.0)
		p.vel = Vector2(p.move.x * 260.0, -1050.0 * clampf(1.0 - p.act_t / 0.4, 0.0, 1.0))
		if p.pos.y < 40.0:
			p.vel.y = 0.0
		p.pos += p.vel * DT
		if (not holding and p.act_t > 0.3) or p.act_t > 2.0:
			p.phase = 1
			p.act_t = 0.0
			# Toujours vers le bas, incliné selon la visée.
			p.dir = Vector2(clampf(dir.x, -0.8, 0.8), maxf(dir.y, 0.6)).normalized()
			_event("dive", p.pos, p.id)
		return
	p.vel = p.dir * 1750.0
	for i in 2:
		p.pos += p.vel * DT * 0.5
		if _land_if_touching(p):
			_drop_act(p)
			_shockwave(p)
			return
	if p.act_t > 1.5:
		_drop_act(p)


func _step_drill(p: Player, holding: bool, dir: Vector2) -> void:
	var inside := false
	for pl in platforms:
		if pl.solid() and pl.distance(p.pos) < p.radius() * 0.3:
			inside = true
			pl.vel += p.vel * 0.25 * DT
	var steer := angle_difference(p.vel.angle(), dir.angle())
	if inside:
		var speed := move_toward(p.vel.length(), 560.0, 900.0 * DT)
		p.vel = Vector2.from_angle(p.vel.angle() + clampf(steer, -8.0 * DT, 8.0 * DT)) * speed
	else:
		p.vel = p.vel.rotated(clampf(steer, -2.0 * DT, 2.0 * DT))
		p.vel.y += gravity * 0.75 * DT
		p.vel = p.vel.limit_length(1200.0)
	if inside != (p.phase == 1):
		p.phase = 1 if inside else 0
		if not inside:
			p.vel *= 1.45
		_event("drill", p.pos, p.id)
	p.pos += p.vel * DT
	p.normal = -p.vel.normalized()
	if (not inside and not holding) or p.act_t > 5.0:
		_drop_act(p)


## Le joueur devient un petit carré, posé bien à plat sur son support.
func _start_build(p: Player) -> void:
	var r := p.radius()
	var tilt := wrapf(p.normal.angle() + PI / 2, -PI / 4, PI / 4) if p.plat else 0.0
	var pl := _add_platform(p.pos, r * 0.55, r * 0.45, tilt, r * 0.55)
	pl.made_by = p.owner_id
	pl.building = true
	p.built = pl
	p.plat = null
	p.vel = Vector2.ZERO
	_event("place", p.pos, 0)


## Les côtés tournés vers le curseur avancent jusqu'à lui : on dessine son rectangle.
func _step_build(p: Player, holding: bool, dir: Vector2) -> void:
	var pl := p.built
	if pl == null or not pl.solid():
		_finish_platform(p)
		return
	var edge := Vector2(pl.half, pl.tall) * pl.scale + Vector2.ONE * pl.rad()
	p.charge = minf(1.0, pl.area() / BUILD_AREA)
	if p.charge < 1.0:
		var to := (dir * p.reach).rotated(-pl.angle)
		var want := Vector2(maxf(0.0, absf(to.x) - edge.x), maxf(0.0, absf(to.y) - edge.y))
		want = want.min((Vector2.ONE * BUILD_SIDE - edge * 2.0).max(Vector2.ZERO)).limit_length(BUILD_SPEED * DT)
		pl.half += want.x * 0.5
		pl.tall += want.y * 0.5
		pl.shift((want * 0.5 * to.sign()).rotated(pl.angle))
		pl.blame(p.owner_id)
	p.pos = pl.pos
	p.normal = Vector2.UP.rotated(pl.angle)
	if (not holding and p.act_t > 0.2) or p.act_t > BUILD_TIME:
		_finish_platform(p)


func _finish_platform(p: Player) -> void:
	var pl := p.built
	_drop_act(p)
	if pl == null or not pl.solid():
		return
	var mine := platforms.filter(func(o: Platform) -> bool: return o.made_by == p.owner_id)
	if mine.size() > MAX_PLATFORMS or platforms.size() > MAX_ALL_PLATFORMS:
		mine[0].dead = true
		_event("vanish", mine[0].pos, 1)
	# On ressort par le premier côté dégagé, le dessus de préférence.
	for way: Vector2 in [Vector2.UP, Vector2.LEFT, Vector2.RIGHT, Vector2.DOWN]:
		p.pos = pl.snap(pl.pos + way * 4000.0, p.radius() + 2.0)
		p.vel = way * 420.0 + Vector2.UP * 100.0
		if not platforms.any(func(o: Platform) -> bool: return o != pl and o.solid() and o.distance(p.pos) < p.radius()):
			break
	_event("place", pl.pos, 0)


## Tient un objet à bout de bras, du côté visé.
func _hold_out(p: Player, dir: Vector2) -> void:
	p.held.pos = p.pos + dir * (p.radius() + p.held.radius)
	p.held.vel = dir


func _step_beam(p: Player, holding: bool) -> void:
	if not holding or p.act_t > BEAM_WINDUP + BEAM_TIME:
		_drop_act(p)
		return
	var turn := angle_difference(p.dir.angle(), p.aim)
	var rate := (1.6 if p.phase == 1 else 9.0) * DT
	p.dir = p.dir.rotated(clampf(turn, -rate, rate))
	if p.act_t < BEAM_WINDUP:
		p.point = p.pos
		return
	if p.phase == 0:
		p.phase = 1
		_event("beam", p.pos, p.id, p)
	var from := p.pos + p.dir * (p.radius() + 6.0)
	var hit := _raycast(from, p.dir, null, false, true)
	p.point = hit["points"][-1]
	if hit["platform"]:
		hit["platform"].blame(p.owner_id)
		hit["platform"].push(p.point, p.dir * 260.0 * DT)
	_burn(from, p.point, 13.0, p, Abilities.BEAM)
	_blow(from, p)


## Le rayon chasse devant lui tout ce qu'il n'a pas fait sauter, trous noirs compris.
func _blow(from: Vector2, p: Player) -> void:
	for e in entities:
		if not e.active() or e.holder or e.kind in [Kind.HOOK, Kind.SPIKE, Kind.CLOUD] \
				or _segment_distance(e.pos, from, p.point) > 13.0 + e.radius:
			continue
		e.plat = null
		if e.kind == Kind.BOULDER:
			e.owner = p.owner_id
		# Plus un trou noir est gros, moins il bouge.
		var weight := clampf(HOLE_MASS / maxf(e.mass, HOLE_MASS), 0.1, 1.0)
		e.vel = (e.vel + p.dir * 3600.0 * weight * DT).limit_length(1500.0)


func _step_magnet(p: Player, holding: bool, dir: Vector2) -> void:
	p.dir = dir
	if p.held and (p.held.dead or p.held.holder != p):
		p.held = null
	if not holding or p.act_t > 10.0:
		if p.held:
			_launch_held(p, dir * 1400.0)
		else:
			_drop_act(p)
		return
	if p.held:
		p.held.pos = p.pos + dir * (p.radius() + p.held.radius + 6.0)
		p.held.vel = dir
		return
	for e in entities:
		if not e.active() or e.holder or FIXED.has(e.kind) or not _in_cone(p, dir, e.pos):
			continue
		var d := p.pos - e.pos
		e.plat = null
		e.vel += d.normalized() * (900.0 if e.kind == Kind.HOLE else 4600.0) * DT
		e.vel = e.vel.limit_length(1500.0)
		if LOOSE.has(e.kind) and d.length() < p.radius() + e.radius + 34.0:
			p.held = e
			e.holder = p
			e.phase = 1 if e.kind == Kind.MISSILE else 0
			_event("grab", e.pos, 0)
			return
	for o in players:
		if o.owner_id != p.owner_id and not spares(p.owner_id, o) and o.present() and _in_cone(p, dir, o.pos):
			var d := p.pos - o.pos
			if d.length() > 90.0 and not is_frozen(o.owner_id):
				_shove(o, d.normalized() * 3000.0 * DT, p.owner_id)
				o.vel = o.vel.limit_length(900.0)


func _in_cone(p: Player, dir: Vector2, at: Vector2) -> bool:
	var rel := at - p.pos
	var along := rel.dot(dir)
	return along > 0.0 and along < MAGNET_RANGE and absf(rel.dot(dir.orthogonal())) < 34.0 + along * 0.13


func _grab(p: Player) -> void:
	for e in entities:
		if e.active() and not e.holder and (LOOSE.has(e.kind) or e.kind == Kind.ENGINE or e.kind == Kind.COIL) \
				and e.pos.distance_to(p.pos) < p.radius() + e.radius + 45.0:
			p.held = e
			break
	if p.held == null:
		var pl := p.plat
		p.held = _add_entity(Kind.BOULDER, p.owner_id, p.pos, 21.0 * clampf(p.scale, 0.7, 1.6))
		pl.target_scale = maxf(0.4, pl.target_scale * 0.93)
	p.held.holder = p
	p.held.plat = null
	p.held.phase = 1 if p.held.kind == Kind.MISSILE else 0
	_event("grab", p.pos, 0)


func _launch_held(p: Player, vel: Vector2) -> void:
	var e := p.held
	_drop_act(p)
	e.pos = p.pos + vel.normalized() * (p.radius() + e.radius + 4.0)
	e.vel = vel
	e.owner = p.owner_id
	# Une mèche allumée ne se rembobine pas.
	if e.kind != Kind.MINE and e.kind != Kind.GRENADE:
		e.age = 0.0
	_event("shoot", e.pos, e.kind)


# --- Grappin -----------------------------------------------------------------

func _step_rope(p: Player, pressed: int) -> void:
	var h := p.hook
	if h == null:
		return
	var slot := p.hook_slot
	var reeling := p.buttons & (2 << slot) != 0
	var tied := h.plat != null or h.victim != null
	var lost := h.dead or (h.victim and not h.victim.present())
	if tied and not lost:
		if p.plat and not reeling and h.age > 0.15:
			lost = true
		elif not p.plat and pressed & BTN_JUMP:
			lost = true
			p.vel = p.vel * 1.15 + Vector2.UP * 380.0
			_event("jump", p.pos, 0, p)
	if lost:
		h.dead = true
		p.hook = null
		p.cooldowns[slot] = Abilities.LIST[Abilities.GRAPPLE]["cd"]
		return
	if not tied:
		return
	if p.rope <= 0.0:
		p.rope = p.pos.distance_to(h.pos)
	if reeling:
		var d := h.pos - p.pos
		if h.victim:
			if d.length() > 80.0 and not is_frozen(h.victim.owner_id):
				_shove(h.victim, -d.normalized() * 4200.0 * DT, p.owner_id)
				h.victim.vel = h.victim.vel.limit_length(1100.0)
		elif d.length() > p.radius() + 14.0:
			p.plat = null
			p.vel += d.normalized() * 4200.0 * DT
			p.vel = p.vel.limit_length(1050.0)
			p.rope = minf(p.rope, d.length())


func _hold_rope(p: Player) -> void:
	if p.hook == null or p.hook.plat == null or p.plat:
		return
	var d := p.pos - p.hook.pos
	if d.length() > p.rope:
		var n := d.normalized()
		p.pos = p.hook.pos + n * p.rope
		p.vel -= n * maxf(0.0, p.vel.dot(n))


# --- Effets de zone ----------------------------------------------------------

func _gust(p: Player) -> void:
	_event("gust", p.pos, GUST_RANGE)
	for o in players:
		var d := o.pos - p.pos
		if o.owner_id != p.owner_id and not spares(p.owner_id, o) and o.present() and d.length() < GUST_RANGE:
			if o.act == Abilities.DASH:
				_drop_act(o)
			_shove(o, d.normalized() * 1000.0 + Vector2.UP * 250.0, p.owner_id, true)
	_push_things(p.pos, GUST_RANGE, 900.0, 350.0, p.plat, p.owner_id)
	if p.plat:
		# Action, réaction : sa propre plateforme part à l'opposé.
		p.plat.blame(p.owner_id)
		p.plat.push(p.pos, -p.normal * 700.0)
		p.plat.shift_home(-p.normal * 60.0)


func _shockwave(p: Player) -> void:
	var reach := SHOCK_RANGE * sqrt(p.scale)
	_event("shock", p.pos, reach)
	if p.plat:
		p.plat.push(p.pos, -p.normal * 420.0)
	for o in players:
		var d := o.pos - p.pos
		if o.owner_id == p.owner_id or not o.present() or d.length() > reach:
			continue
		if d.length() < reach * 0.32 + o.radius():
			kill(o, p.owner_id, Abilities.METEOR)
		else:
			_shove(o, d.normalized() * 850.0 + Vector2.UP * 300.0, p.owner_id)
	_push_things(p.pos, reach, 700.0, 250.0, p.plat, p.owner_id)


func _push_things(pos: Vector2, reach: float, speed: float, push: float, except: Platform, by: int) -> void:
	for e in entities:
		var d := e.pos - pos
		if d.length() < reach and not FIXED.has(e.kind) and not e.holder:
			e.plat = null
			e.vel = d.normalized() * maxf(speed, e.vel.length())
	for pl in platforms:
		if pl != except and pl.solid() and pl.distance(pos) < reach:
			var away := (pl.pos - pos).normalized()
			pl.blame(by)
			pl.push(pl.axis_point(pos), away * push)
			pl.shift_home(away * push * 0.08)


func _explode(pos: Vector2, radius: float, owner: int, cause: int) -> void:
	_event("explosion", pos, radius)
	for p: Player in players.duplicate():
		if not p.present():
			continue
		var d := p.pos - pos
		if d.length() < radius + p.radius() * 0.7:
			kill(p, owner, cause)
		if p.alive and d.length() < radius * 2.0 and p.act != Abilities.PLATFORM:
			_shove(p, d.normalized() * 650.0, owner)
	for pl in platforms:
		if pl.solid() and pl.distance(pos) < radius:
			pl.blame(owner)
			pl.push(pl.axis_point(pos), (pl.pos - pos).normalized() * 420.0)
	for e: Entity in entities.duplicate():
		if e.active() and e.pos.distance_to(pos) < radius + e.radius:
			_ignite(e, owner)
			if e.kind == Kind.BOULDER:
				e.vel += (e.pos - pos).normalized() * 700.0
			elif e.kind == Kind.TOTEM or e.kind == Kind.COIL or e.kind == Kind.ENGINE:
				e.dead = true
				_event("hit", e.pos, 0)


## Met le feu à ce qui peut exploser.
func _ignite(e: Entity, owner: int) -> void:
	match e.kind:
		Kind.CLOUD:
			if e.phase == 0:
				e.phase = 1
				e.timer = randf_range(0.10, 0.25)
				e.owner = owner if owner != 0 else e.owner
		Kind.MINE:
			e.dead = true
			_explode(e.pos, 115.0 * e.power, e.owner, Abilities.MINE)
		Kind.GRENADE:
			e.dead = true
			_explode(e.pos, 130.0 * e.power, e.owner, Abilities.GRENADE)
		Kind.MISSILE:
			e.dead = true
			_explode(e.pos, 105.0 * e.power, e.owner, Abilities.MISSILE)
		Kind.SMOKE:
			_open_smoke(e)


## Ligne mortelle (rayon, éclair). spare : joueur épargné, ou null.
func _burn(a: Vector2, b: Vector2, width: float, spare: Player, cause: int, owner := 0) -> void:
	if spare:
		owner = spare.owner_id
	for p: Player in players.duplicate():
		if p != spare and p.present() and _segment_distance(p.pos, a, b) < width + p.radius() * 0.85:
			kill(p, owner, cause)
	for e: Entity in entities.duplicate():
		if e.active() and not e.holder and _segment_distance(e.pos, a, b) < width + e.radius:
			_ignite(e, owner)


static func _segment_distance(p: Vector2, a: Vector2, b: Vector2) -> float:
	return p.distance_to(Geometry2D.get_closest_point_to_segment(p, a, b))


# --- Rayons ------------------------------------------------------------------

## Avance par bonds jusqu'au premier obstacle. Rebondit une fois sur l'eau.
func _raycast(from: Vector2, dir: Vector2, skip: Player, bounce: bool, only_platforms := false) -> Dictionary:
	var out := {"points": [from], "platform": null, "player": null, "entity": null}
	var pos := from
	var left := RAY_RANGE
	while left > 0.0:
		var near := 70.0
		for pl in platforms:
			if pl.solid():
				var d := pl.distance(pos)
				if d < 3.0:
					out["platform"] = pl
				near = minf(near, d)
		if not only_platforms:
			for p in players:
				if p.present() and p != skip:
					var d := pos.distance_to(p.pos) - p.radius()
					if d < 3.0:
						out["player"] = p
					near = minf(near, d)
			for e in entities:
				if e.active() and e.kind != Kind.HOOK and not (skip and e.holder == skip):
					var d := pos.distance_to(e.pos) - maxf(e.radius, 13.0)
					if d < 3.0:
						out["entity"] = e
					near = minf(near, d)
		if out["platform"] or out["player"] or out["entity"]:
			break
		var hop := maxf(near, 3.0)
		if dir.y > 0.0 and pos.y + dir.y * hop >= water:
			pos += dir * maxf(0.0, (water - pos.y) / dir.y)
			if not bounce:
				break
			bounce = false
			skip = null
			out["points"].append(pos)
			dir.y = -dir.y
			left -= hop
			pos += dir * 2.0
			continue
		pos += dir * hop
		left -= hop
	out["points"].append(pos)
	return out


func _fire_ray(p: Player, ability: int, dir: Vector2) -> void:
	var hit := _raycast(p.pos + dir * (p.radius() + 4.0), dir, p, true)
	_event("ray", p.pos, [ability, hit["points"]])
	var end: Vector2 = hit["points"][-1]
	var target: Player = hit["player"]
	var e: Entity = hit["entity"]
	var pl: Platform = hit["platform"]
	match ability:
		Abilities.GROWTH, Abilities.SHRINK:
			var grow := ability == Abilities.GROWTH
			var factor := 1.45 if grow else 0.65
			if target:
				target.target_scale = clampf(target.target_scale * factor, MIN_SCALE, MAX_SCALE)
			elif e:
				if e.kind == Kind.HOLE:
					e.mass *= 1.4 if grow else 0.6
				else:
					var before := e.power
					e.power = clampf(e.power * (1.7 if grow else 0.55), MIN_SCALE, MAX_SCALE)
					e.radius *= e.power / before
			elif pl:
				pl.target_scale = clampf(pl.target_scale * factor, MIN_SCALE, MAX_SCALE)
			if target or e or pl:
				_event("resize", end, ability)
		Abilities.BLINK_GUN:
			if target and not target.is_protected():
				_drop_act(target)
				target.gone_t = 1.2
				target.plat = null
				target.vel = Vector2.ZERO
				target.hit_by = p.owner_id
				target.hit_t = BLAME_TIME
				p.cooldowns[p.act_slot] = 5.0
				_event("vanish", target.pos, 1)
			elif e:
				e.gone_t = 4.0
				e.plat = null
				_event("vanish", e.pos, 1)
			elif pl and pl.shake_t <= 0.0:
				pl.shake_t = 1.0
				_event("resize", end, ability)
		Abilities.DUPLICATOR:
			if target:
				_split_player(target)
			elif e:
				_split_entity(e)
			elif pl:
				_split_platform(pl, p)


## Mitose : la cible s'étire et se divise en deux moitiés égales, qui s'écartent
## de part et d'autre puis reprennent leur taille.
func _split_player(target: Player) -> void:
	var owner := get_player(target.owner_id)
	if owner == null or not owner.alive:
		return
	var clones := players.filter(func(o: Player) -> bool: return o.owner_id == owner.id and o.is_clone())
	if clones.size() >= 2:
		return
	var side := target.normal.orthogonal() if target.plat else Vector2.RIGHT
	var up := target.normal if target.plat else Vector2.UP
	var c := Player.new()
	c.id = -1000 - _new_id()
	c.owner_id = owner.id
	c.team = owner.team
	c.abilities = owner.abilities.duplicate()
	c.target_scale = target.target_scale
	c.normal = target.normal
	c.buttons = 0xff
	c.life = 14.0
	c.shield_t = 0.4
	target.scale *= 0.7
	c.scale = target.scale
	var middle := target.pos
	var spread := target.radius() * 0.55
	for half: Array in [[target, -1.0], [c, 1.0]]:
		var p: Player = half[0]
		p.pos = middle + side * spread * half[1]
		p.vel = side * 260.0 * half[1] + up * 240.0
		p.plat = null
	players.append(c)
	_event("split", middle, [0, target.id, c.id])


func _split_entity(e: Entity) -> void:
	if e.kind == Kind.TOTEM or e.kind == Kind.MARKER or entities.size() >= MAX_ENTITIES:
		return
	var c := _add_entity(e.kind, e.owner, e.pos, e.radius)
	c.power = e.power
	c.age = e.age
	c.mass = e.mass
	c.timer = e.timer
	c.phase = e.phase
	c.vel = e.vel
	if e.plat:
		var tangent := e.plat.normal_at(e.pos).orthogonal()
		var middle := e.pos
		c.plat = e.plat
		c.pos = e.plat.snap(middle + tangent * 28.0, e.radius * 0.6)
		e.pos = e.plat.snap(middle - tangent * 28.0, e.radius * 0.6)
		if c.kind == Kind.SPIKE:
			c.age = 0.0
	else:
		# En vol, les deux moitiés divergent autour de la trajectoire d'origine.
		var fast := e.vel.length() > 60.0
		var across := e.vel.normalized().orthogonal() if fast else Vector2.RIGHT
		for half: Array in [[e, -1.0], [c, 1.0]]:
			var o: Entity = half[0]
			o.pos += across * half[1] * e.radius * 0.8
			o.vel += across * half[1] * (maxf(120.0, e.vel.length() * 0.16) if o.kind != Kind.HOLE else 420.0)
	if e.kind == Kind.COIL and e.link == 0:
		c.link = e.id
		e.link = c.id
	_event("split", e.pos.lerp(c.pos, 0.5), [1, e.id, c.id])


func _split_platform(pl: Platform, p: Player) -> void:
	if platforms.size() >= MAX_ALL_PLATFORMS or pl.building:
		return
	# Coupée en travers : chaque moitié occupe sa part, puis repousse l'autre en grandissant.
	var dir := Vector2.from_angle(pl.angle)
	var part := (pl.half * pl.scale + pl.rad()) * 0.5
	var c := _add_platform(pl.pos + dir * part, pl.half, pl.radius, pl.home_angle, pl.tall)
	c.angle = pl.angle
	c.prev_angle = pl.angle
	c.tilt = pl.tilt
	c.spin = pl.spin
	c.sway = pl.sway
	c.period = pl.period
	c.home = pl.home + dir * part
	c.vel = pl.vel + dir * 200.0
	c.scale = pl.scale * 0.5
	c.target_scale = pl.target_scale
	c.made_by = p.owner_id
	for o in players:
		if o.plat == pl and (o.pos - pl.pos).dot(dir) > 0.0:
			o.plat = c
	for e in entities:
		if e.plat == pl and (e.pos - pl.pos).dot(dir) > 0.0:
			e.plat = c
	pl.pos -= dir * part
	pl.prev = pl.pos
	pl.home -= dir * part
	pl.vel -= dir * 200.0
	pl.scale *= 0.5
	_event("split", (pl.pos + c.pos) * 0.5, [2, pl.id, c.id])


# --- Objets ------------------------------------------------------------------

func _add_entity(kind: int, owner: int, pos: Vector2, radius: float) -> Entity:
	var e := Entity.new()
	e.id = _new_id()
	e.kind = kind
	e.owner = owner
	e.pos = pos
	e.radius = radius
	entities.append(e)
	return e


func _shoot(p: Player, kind: int, vel: Vector2, radius: float) -> Entity:
	var e := _add_entity(kind, p.owner_id, p.pos + vel.normalized() * (p.radius() + radius * 0.5), radius)
	e.vel = vel
	_event("shoot", e.pos, kind)
	return e


## Fixe un objet au sol sous le joueur (ou le laisse tomber s'il est en l'air).
func _attach(p: Player, kind: int, pos: Vector2, radius: float) -> Entity:
	var e := _add_entity(kind, p.owner_id, pos, radius)
	e.plat = p.plat
	_event("place", pos, 0)
	return e


## Fait de la place pour un objet de plus sans dépasser count : les plus anciens disparaissent.
func _limit(owner: int, kind: int, count: int) -> void:
	var mine := entities.filter(func(e: Entity) -> bool: return e.kind == kind and e.owner == owner and not e.dead)
	for i in mine.size() - count + 1:
		mine[i].dead = true


func _find_totem(id: int) -> Entity:
	return _find(id, Kind.TOTEM)


func _find(owner: int, kind: int) -> Entity:
	for e in entities:
		if e.kind == kind and e.owner == owner and not e.dead:
			return e
	return null


func _by_id(id: int) -> Entity:
	for e in entities:
		if e.id == id and not e.dead:
			return e
	return null


func _place_coil(p: Player) -> void:
	_limit(p.owner_id, Kind.COIL, 6)
	var partner: Entity = null
	for e in entities:
		if e.kind == Kind.COIL and e.owner == p.owner_id and not e.dead and e.link == 0:
			partner = e
	var coil := _attach(p, Kind.COIL, p.pos, 15.0)
	if partner:
		coil.link = partner.id
		partner.link = coil.id


## La pointe traverse la plateforme et sort toujours de l'autre côté.
func _place_spike(p: Player) -> void:
	var pl := p.plat
	var at := pl.opposite(p.pos, p.normal)
	var e := _attach(p, Kind.SPIKE, at, 4.0)
	e.vel = pl.normal_at(at + pl.normal_at(at))


func _teleport(p: Player) -> void:
	var marker := _find(p.owner_id, Kind.MARKER)
	if marker == null:
		_attach(p, Kind.MARKER, p.pos, 14.0)
		p.cooldowns[p.act_slot] = 0.0
		return
	var here := p.pos
	var shift := marker.pos - here
	marker.dead = true
	_event("blink", here, p.id)
	_event("blink", marker.pos, p.id)
	var near := 45.0 * p.scale
	var far := 72.0 * marker.power
	for o in players:
		if o.present():
			if o.pos.distance_to(here) < near:
				o.pos += shift
				o.plat = null
			elif o.pos.distance_to(here + shift) < far:
				o.pos -= shift
				o.plat = null
				o.hit_by = p.owner_id
				o.hit_t = BLAME_TIME
	for e in entities:
		if e.active() and not e.holder and e.kind != Kind.HOOK:
			if e.pos.distance_to(here) < near:
				e.pos += shift
				e.plat = null
			elif e.pos.distance_to(here + shift) < far:
				e.pos -= shift
				e.plat = null
	p.vel = Vector2.ZERO
	_land_if_touching(p)


func _step_entity(e: Entity) -> void:
	e.age += DT
	if e.gone_t > 0.0:
		e.gone_t -= DT
		if e.gone_t <= 0.0:
			_event("vanish", e.pos, 0)
		return
	if e.plat and not e.plat.solid():
		e.plat = null
	if e.holder:
		if e.kind == Kind.GRENADE and e.age > FUSE:
			_ignite(e, e.owner)
		return
	match e.kind:
		Kind.GRENADE:
			_step_ball(e, 1300.0, 0.5)
			var close := _player_hit(e, 0.35)
			if e.age > FUSE or (close and close.owner_id != e.owner):
				_ignite(e, e.owner)
		Kind.SMOKE:
			e.vel.y += 1300.0 * DT
			e.pos += e.vel * DT
			if e.age > 5.0 or _platform_hit(e) or _player_hit(e, 0.3):
				_open_smoke(e)
		Kind.CLOUD:
			_step_cloud(e)
		Kind.ARROW:
			_step_arrow(e)
		Kind.MISSILE:
			if e.phase == 1:
				e.vel = e.vel.normalized() * minf(1500.0, e.vel.length() + 1500.0 * DT)
			e.pos += e.vel * DT
			if _player_hit(e, 0.35) or _platform_hit(e) or e.age > 7.0:
				_ignite(e, e.owner)
		Kind.MINE:
			_step_mine(e)
		Kind.BOULDER:
			_step_boulder(e)
		Kind.HOLE:
			_step_hole(e)
		Kind.HOOK:
			_step_hook(e)
		Kind.TOTEM, Kind.MARKER:
			_stick(e)
		Kind.ENGINE:
			_step_engine(e)
		Kind.SPIKE:
			_step_spike(e)
		Kind.COIL:
			_step_coil(e)
	if (e.pos.y > water + 30.0 and e.kind != Kind.HOLE) or e.pos.y < -1500.0 or absf(e.pos.x - WORLD.x / 2) > WORLD.x / 2 + OUT_SIDE + e.radius:
		e.dead = true


## Reste collé à sa plateforme, ou tombe jusqu'à la prochaine.
func _stick(e: Entity) -> void:
	if e.plat:
		e.pos = e.plat.snap(e.plat.carry(e.pos), e.radius * 0.6)
		return
	e.vel.y += 1500.0 * DT
	e.pos += e.vel * DT
	e.plat = _platform_hit(e)
	if e.plat:
		e.vel = Vector2.ZERO


func _step_ball(e: Entity, weight: float, bounce: float) -> Platform:
	e.vel.y += weight * (gravity / GRAVITY) * DT
	e.pos += e.vel * DT
	var pl := _platform_hit(e)
	if pl:
		var n := pl.normal_at(e.pos)
		e.pos = pl.snap(e.pos, e.radius)
		var into := (e.vel - pl.vel).dot(n)
		if into < 0.0:
			e.vel -= n * into * (1.0 + bounce)
			e.vel *= 0.985
			if into < -160.0:
				_event("bounce", e.pos - n * e.radius, e.kind)
	return pl


func _step_arrow(e: Entity) -> void:
	if e.phase == 1:
		if e.plat == null:
			e.phase = 0
			e.age = 0.0
			return
		# Plantée : décorative, mais peut être ramassée ou dupliquée.
		e.pos = e.plat.carry(e.pos)
		e.vel = e.vel.rotated(e.plat.angle - e.plat.prev_angle)
		e.dead = e.dead or e.age > 9.0
		return
	e.vel.y += 550.0 * (gravity / GRAVITY) * DT
	e.pos += e.vel * DT
	var victim := _player_hit(e, 5.0)
	if victim:
		if victim.is_protected():
			e.vel = e.vel.bounce((e.pos - victim.pos).normalized()) * 0.6
			_event("hit", e.pos, 0)
		else:
			e.dead = true
			kill(victim, e.owner, Abilities.BOW)
		return
	for o in entities:
		if o != e and o.active() and o.kind != Kind.ARROW and o.pos.distance_to(e.pos) < o.radius + e.radius \
				and (o.kind == Kind.MINE or o.kind == Kind.GRENADE):
			e.dead = true
			_ignite(o, e.owner)
			return
	var pl := _platform_hit(e)
	if pl:
		pl.push(e.pos, e.vel * 0.06)
		e.plat = pl
		e.phase = 1
		e.age = 0.0
		_event("stick", e.pos, 0)


func _step_mine(e: Entity) -> void:
	match e.phase:
		0:
			e.vel *= 0.955
			e.pos += e.vel * DT + Vector2(0, sin(e.age * 3.0) * 0.25)
			if _platform_hit(e):
				var pl := _platform_hit(e)
				e.pos = pl.snap(e.pos, e.radius)
				e.vel = e.vel.bounce(pl.normal_at(e.pos)) * 0.5
			if e.age > MINE_ARM:
				var near := _closest_player(e)
				if near and near.pos.distance_to(e.pos) < MINE_RANGE * e.power + near.radius():
					e.phase = 1
					e.timer = 0.36
					_event("alert", e.pos, 0)
		1:
			e.timer -= DT
			if e.timer <= 0.0:
				e.phase = 2
				e.timer = 0.75
		2:
			var prey := _closest_player(e)
			if prey:
				e.vel = e.vel.lerp((prey.pos - e.pos).normalized() * 760.0, 0.16)
			e.pos += e.vel * DT
			e.timer -= DT
			if e.timer <= 0.0 or _platform_hit(e) or (prey and prey.pos.distance_to(e.pos) < prey.radius() + e.radius + 8.0):
				_ignite(e, e.owner)


func _step_boulder(e: Entity) -> void:
	var speed := e.vel.length()
	_step_ball(e, 1700.0, 0.42)
	for p: Player in players.duplicate():
		if not p.present() or (p.owner_id == e.owner and e.age < 0.35) or spares(e.owner, p):
			continue
		var d := p.pos - e.pos
		if d.length() > p.radius() + e.radius:
			continue
		if (e.vel - p.vel).length() > 330.0 and speed > 260.0:
			kill(p, e.owner, Abilities.THROW)
		else:
			e.vel -= d.normalized() * 60.0
			e.pos -= d.normalized() * 2.0
	if e.age > 9.0:
		e.dead = true
		_event("crumble", e.pos, 0)


func _open_smoke(e: Entity) -> void:
	if e.dead:
		return
	e.dead = true
	_limit(e.owner, Kind.CLOUD, MAX_CLOUDS - 8)
	_event("smoke", e.pos, 0)
	for i in 9:
		if entities.size() >= MAX_ENTITIES:
			break
		var c := _add_entity(Kind.CLOUD, e.owner, e.pos, 46.0 * e.power)
		c.power = e.power
		c.vel = Vector2.from_angle(i * TAU / 8.0 + 0.3) * (260.0 * e.power if i < 8 else 0.0) + e.vel * 0.12
		c.timer = SMOKE_TIME * randf_range(0.9, 1.1)


func _step_cloud(e: Entity) -> void:
	e.vel *= 0.95
	e.pos += e.vel * DT
	e.timer -= DT
	if e.timer <= 0.0:
		e.dead = true
		if e.phase == 1:
			_explode(e.pos, 72.0 * e.power, e.owner, Abilities.SMOKE)
	elif e.phase == 0 and e.timer < 1.5:
		# Se dissipe au lieu de disparaître d'un coup.
		e.radius *= 0.98


func _step_engine(e: Entity) -> void:
	_stick(e)
	if e.age > ENGINE_TIME or e.pos.y > water:
		e.dead = true
		_event("crumble", e.pos, 0)
		return
	if e.plat == null:
		return
	var thrust := -e.plat.normal_at(e.pos)
	e.vel = thrust
	var force := smoothstep(0.0, 0.5, e.age) * smoothstep(ENGINE_TIME, ENGINE_TIME - 0.8, e.age) * e.power
	var pl := e.plat
	pl.blame(e.owner)
	pl.push(e.pos, thrust * 1400.0 * force * DT)
	pl.shift_home(thrust * 85.0 * force * DT)
	pl.home_angle += (e.pos - pl.pos).cross(thrust) / (pl.half * pl.scale + pl.rad()) * 0.35 * force * DT


func _step_spike(e: Entity) -> void:
	if e.age > 1.15 or e.plat == null:
		e.dead = true
		return
	e.pos = e.plat.snap(e.plat.carry(e.pos), 0.0)
	e.vel = e.plat.normal_at(e.pos + e.vel)
	if e.age - DT < 0.22 and e.age >= 0.22:
		_event("spike", e.pos, 0)
	var length := spike_length(e.age) * e.power
	if length < 20.0:
		return
	var tip := e.pos + e.vel * length
	_burn(e.pos, tip, 9.0 * e.power, null, Abilities.SPIKE, e.owner)
	if e.age < 0.62:
		for p in players:
			var d := p.pos - tip
			if p.present() and d.length() < 90.0:
				_shove(p, e.vel * 2600.0 * DT + d.normalized() * 1400.0 * DT, e.owner)
		for pl in platforms:
			if pl != e.plat and pl.solid() and pl.distance(tip) < 20.0:
				pl.push(tip, e.vel * 900.0 * DT)


func _step_coil(e: Entity) -> void:
	_stick(e)
	if e.link == 0:
		return
	var twin := _by_id(e.link)
	if twin == null:
		e.link = 0
		return
	if e.id > twin.id and e.active() and twin.active() and e.age > COIL_ARM:
		_burn(e.pos, twin.pos, 8.0, null, Abilities.TESLA, e.owner)


func _step_hook(e: Entity) -> void:
	if e.victim:
		e.pos = e.victim.pos
		return
	if e.phase == 1:
		if e.plat == null or e.age > 10.0:
			e.dead = true
		else:
			e.pos = e.plat.carry(e.pos)
		return
	e.pos += e.vel * DT
	for p in players:
		if p.present() and p.owner_id != e.owner and not spares(e.owner, p) and p.pos.distance_to(e.pos) < p.radius() + 14.0:
			e.victim = p
	e.plat = _platform_hit(e)
	if e.plat or e.victim:
		e.phase = 1
		e.age = 0.0
		var p := get_player(e.owner)
		if p:
			p.rope = 0.0
		_event("stick", e.pos, 0)
	elif e.age > 0.8:
		e.dead = true


## Permanent. Tout ce qu'il mange l'alourdit : son rayon, sa portée et sa force
## grandissent ensemble.
func _step_hole(e: Entity) -> void:
	e.vel *= 0.97
	e.pos += e.vel * DT
	e.radius = 26.0 * sqrt(e.mass / HOLE_MASS)
	if e.mass < 4.0:
		e.dead = true
		_event("fizzle", e.pos, 0)
		return
	if e.age < 0.7:
		return
	var force := sqrt(e.mass / HOLE_MASS)
	var reach := HOLE_RANGE * force
	for p: Player in players.duplicate():
		if not p.present() or spares(e.owner, p):
			continue
		var d := e.pos - p.pos
		if d.length() < e.radius + p.radius() * 0.4:
			kill(p, e.owner, Abilities.BLACK_HOLE, true)
			e.mass += 6.0 * maxf(0.5, p.scale)
		elif d.length() < reach and p.act != Abilities.DASH and p.act != Abilities.PLATFORM:
			if p.plat and d.length() < 190.0 * force:
				p.plat = null
			if not p.plat:
				_shove(p, d.normalized() * lerpf(3600.0, 700.0, d.length() / reach) * force * DT, e.owner)
	for o in entities:
		if o == e or not o.active() or o.holder or o.plat:
			continue
		var d := e.pos - o.pos
		if d.length() > reach:
			continue
		if o.kind == Kind.HOLE:
			o.vel += d.normalized() * 260.0 * force * DT
			if e.mass >= o.mass and d.length() < e.radius + o.radius and o.age > 0.7:
				o.dead = true
				e.mass += o.mass
				_event("merge", e.pos, 0)
		else:
			o.vel += d.normalized() * 3000.0 * force * DT
			if d.length() < e.radius:
				o.dead = true
				e.mass += 0.5 if o.kind == Kind.CLOUD else 2.0
	for pl in platforms:
		if not pl.solid():
			continue
		var d := pl.distance(e.pos)
		if d < e.radius * 0.5:
			pl.eater = e
			e.mass += pl.area() / 2500.0
			_event("devour", e.pos, e.radius)
		elif d < reach * 0.75:
			var pull := (e.pos - pl.pos).normalized() * lerpf(1.0, 0.15, maxf(d, 0.0) / (reach * 0.75)) * force
			pl.vel += pull * 420.0 * DT
			pl.shift_home(pull * 26.0 * DT)
			pl.blame(e.owner)


func _step_modifier() -> void:
	if mod != Mod.BOULDERS or time < START_DELAY + 1.0:
		return
	_boulder_t -= DT
	if _boulder_t <= 0.0:
		_boulder_t = randf_range(0.7, 1.3)
		var e := _add_entity(Kind.BOULDER, 0, Vector2(randf_range(120, WORLD.x - 120), -60), randf_range(16, 32))
		e.vel = Vector2(randf_range(-160, 160), 200)


func _platform_hit(e: Entity) -> Platform:
	for pl in platforms:
		if pl.solid() and pl.distance(e.pos) < e.radius:
			return pl
	return null


## Le tireur est épargné pendant grace secondes, plus ensuite.
func _player_hit(e: Entity, grace: float) -> Player:
	for p in players:
		if p.present() and (p.owner_id != e.owner or e.age > grace) and not spares(e.owner, p) \
				and p.pos.distance_to(e.pos) < p.radius() + e.radius:
			return p
	return null


func _closest_player(e: Entity) -> Player:
	var best: Player = null
	for p in players:
		if p.present() and not spares(e.owner, p) \
				and (best == null or e.pos.distance_squared_to(p.pos) < e.pos.distance_squared_to(best.pos)):
			best = p
	return best
