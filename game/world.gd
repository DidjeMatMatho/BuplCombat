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
const OUT_SIDE := 480.0         ## Distance hors de l'écran au-delà de laquelle on meurt.
const OUT_TOP := 700.0
const EAT_RATIO := 2.0          ## Deux fois plus gros : on mange l'autre.
const EAT_REACH := 16.0
const CRUSH := 0.25             ## Écrasé quand l'autre plateforme arrive à cette part du rayon.
const MIN_SCALE := 0.25
const MAX_SCALE := 100.0        ## L'écran entier est couvert bien avant.

## Causes de mort qui ne sont pas un pouvoir.
const WATER := -1
const SQUASHED := -2
const EATEN := -3
const LOST := -4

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


## Rectangle aux coins arrondis. Sans hauteur ("tall" nul), c'est une capsule ou une bulle.
class Platform:
	var id := 0
	var home := Vector2.ZERO
	var pos := Vector2.ZERO
	var prev := Vector2.ZERO
	var vel := Vector2.ZERO
	var half := 100.0
	var tall := 0.0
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
	var by := 0                 ## Dernier joueur à l'avoir déplacée, et pour combien de temps.
	var by_t := 0.0
	var building := false       ## Encore tenue par le joueur qui la fait pousser.
	var eater: Entity = null    ## Trou noir qui l'avale.
	var eat_t := 0.0
	var dead := false

	func rad() -> float:
		return radius * scale

	func solid() -> bool:
		return gone_t <= 0.0 and not dead and eater == null

	func area() -> float:
		var r := rad()
		return 4.0 * (half * scale + r) * (tall * scale + r) - (4.0 - PI) * r * r

	## Rayon du cercle qui contient toute la plateforme.
	func reach() -> float:
		return Vector2(half, tall).length() * scale + rad()

	func _in_core(p: Vector2) -> bool:
		if tall <= 0.0:
			return false
		var d := (p - pos).rotated(-angle).abs()
		return d.x < half * scale and d.y < tall * scale

	## Point du noyau (la plateforme sans son arrondi) le plus proche de p.
	func core_point(p: Vector2) -> Vector2:
		var dir := Vector2.from_angle(angle)
		var h := half * scale
		if tall <= 0.0:
			return pos + dir * clampf((p - pos).dot(dir), -h, h)
		var side := dir.orthogonal()
		var v := tall * scale
		return pos + dir * clampf((p - pos).dot(dir), -h, h) + side * clampf((p - pos).dot(side), -v, v)

	## Pareil, mais ramené sur le bord quand p est à l'intérieur.
	func axis_point(p: Vector2) -> Vector2:
		if not _in_core(p):
			return core_point(p)
		var d := (p - pos).rotated(-angle)
		if half * scale - absf(d.x) < tall * scale - absf(d.y):
			d.x = half * scale * (1.0 if d.x >= 0.0 else -1.0)
		else:
			d.y = tall * scale * (1.0 if d.y > 0.0 else -1.0)
		return pos + d.rotated(angle)

	func normal_at(p: Vector2) -> Vector2:
		var d := p - axis_point(p)
		if d.length_squared() <= 0.01:
			return Vector2.UP
		return -d.normalized() if _in_core(p) else d.normalized()

	## Distance entre p et la surface (négative à l'intérieur).
	func distance(p: Vector2) -> float:
		var d := p.distance_to(axis_point(p))
		return (-d if _in_core(p) else d) - rad()

	## Point de la surface à l'opposé d'un joueur posé avec la normale n.
	func opposite(p: Vector2, n: Vector2) -> Vector2:
		return snap(p - n * (reach() * 2.0 + p.distance_to(pos)), 0.0)

	func corners() -> PackedVector2Array:
		var x := Vector2.from_angle(angle) * half * scale
		if tall <= 0.0:
			return [pos - x, pos + x]
		var y := Vector2.from_angle(angle + PI / 2) * tall * scale
		return [pos - x - y, pos + x - y, pos + x + y, pos - x + y]

	## Déplace un point accroché à la plateforme comme elle vient de bouger.
	func carry(p: Vector2) -> Vector2:
		return pos + (p - prev).rotated(angle - prev_angle)

	func snap(p: Vector2, gap: float) -> Vector2:
		return axis_point(p) + normal_at(p) * (rad() + gap)

	## Choc à un endroit précis : la plateforme recule et bascule.
	func push(at: Vector2, impulse: Vector2) -> void:
		vel += impulse
		var h := Vector2(half, tall).length() * scale
		tilt_v += (at - pos).cross(impulse) * 0.35 / (h * h * 0.5 + rad() * rad() * 2.0 + 4000.0)
		tilt_v = clampf(tilt_v, -4.0, 4.0)

	## Déplace durablement sa place de repos. Rien ne la retient dans l'écran.
	func shift_home(shift: Vector2) -> void:
		home += shift

	## Déplace tout de suite la plateforme et sa place de repos.
	func shift(by_how: Vector2) -> void:
		pos += by_how
		home += by_how

	func blame(who: int) -> void:
		by = who
		by_t = BLAME_TIME


class Player:
	var id := 0
	var owner_id := 0           ## Différent de id pour un clone.
	var team := -1              ## -1 : chacun pour soi.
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
	var reach := 400.0          ## Distance du curseur.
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
	var built: Platform = null  ## Plateforme en train de pousser.
	var hook: Entity = null
	var hook_slot := 0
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
var teams := {}                 ## id -> équipe (vide : chacun pour soi)
var friendly_fire := true       ## Peut-on blesser son équipe ?
var _next_id := 1
var _flood_at := SUDDEN_DEATH


## roster : liste de {"id": int, "abilities": Array[int]}, avec "team": int en équipes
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
		p.team = roster[i].get("team", -1)
		if p.team >= 0:
			teams[p.id] = p.team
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


## Nombre d'équipes (ou de joueurs, sans équipes) encore en jeu.
func sides_left() -> int:
	var seen := {}
	for p in alive_players():
		seen[Vector2i(0, p.team) if p.team >= 0 else Vector2i(1, p.id)] = true
	return seen.size()


## Même joueur (clone compris) ou même équipe.
func allied(a: int, b: int) -> bool:
	return a == b or (teams.has(a) and teams.get(a) == teams.get(b))


## Vrai si by ne peut pas toucher p : un coéquipier, sans dégâts entre alliés.
func spares(by: int, p: Player) -> bool:
	return not friendly_fire and by != p.owner_id and allied(by, p.owner_id)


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


## inputs : id -> {"move": Vector2, "aim": float, "reach": float, "buttons": int}
func step(inputs: Dictionary) -> void:
	if freeze_t > 0.0:
		freeze_t -= DT
		if freeze_t <= 0.0:
			_event("unfreeze", Vector2.ZERO, freeze_owner)
		for pl in platforms:
			pl.prev = pl.pos
			pl.prev_angle = pl.angle
		_collide_platforms()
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
	if platforms.any(func(pl: Platform) -> bool: return pl.building):
		_collide_platforms()
	for p: Player in players.duplicate():
		if p.plat and p.present():
			_squeeze(p)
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
		if not p.alive:
			continue
		if p.pos.y > water:
			_event("splash", Vector2(p.pos.x, water), 0)
			kill(p, p.hit_by if p.hit_t > 0.0 else 0, WATER, true)
		elif p.pos.x < -OUT_SIDE or p.pos.x > WORLD.x + OUT_SIDE or p.pos.y < -OUT_TOP:
			kill(p, p.hit_by if p.hit_t > 0.0 else 0, LOST, true)
	players = players.filter(func(p: Player) -> bool: return p.alive or not p.is_clone())


## by : responsable (0 : personne). cause : pouvoir, ou WATER, SQUASHED, EATEN, LOST.
## force : tue même un joueur protégé (eau, trou noir).
func kill(p: Player, by := 0, cause := WATER, force := false) -> void:
	if not p.alive or (p.is_protected() and not force):
		return
	if by != 0 and spares(by, p):
		if cause >= 0 or cause == EATEN:
			return
		by = 0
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
	if by != 0 and not allied(by, p.id):
		kills[by] = kills.get(by, 0) + 1
	for c in players:
		if c.owner_id == p.id and c.alive:
			kill(c, 0, WATER, true)


# --- À compléter par sim.gd --------------------------------------------------

func _step_player(_p: Player, _input: Dictionary) -> void: pass
func _step_entity(_e: Entity) -> void: pass
func _step_modifier() -> void: pass
func _drop_act(_p: Player) -> void: pass
func _find_totem(_id: int) -> Entity: return null
func _is_lethal(_p: Player, _other: Player) -> bool: return false
func _digs(_p: Player) -> bool: return false
func _moves_frozen(_e: Entity) -> bool: return true


# --- Plateformes -------------------------------------------------------------

func _add_platform(pos: Vector2, half: float, radius: float, angle := 0.0, tall := 0.0) -> Platform:
	var pl := Platform.new()
	pl.id = _new_id()
	pl.home = pos
	pl.pos = pos
	pl.prev = pos
	pl.half = half
	pl.tall = tall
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
		pl.by_t -= DT
		if pl.eater:
			# Avalée : elle tournoie vers le centre en rapetissant.
			pl.eat_t += DT
			pl.pos = pl.pos.lerp(pl.eater.pos, 0.1)
			pl.angle += 6.0 * DT
			pl.scale *= 0.93
			pl.dead = pl.dead or pl.eat_t > 0.6
			continue
		# Ressort amorti : poussée par une explosion, elle revient à sa place.
		var goal := pl.home + pl.sway * sin(time * TAU / pl.period)
		pl.vel += ((goal - pl.pos) * 14.0 - pl.vel * 3.2) * DT
		pl.pos += pl.vel * DT
		pl.home_angle += pl.spin * DT
		pl.tilt_v += (-pl.tilt * 12.0 - pl.tilt_v * 3.0) * DT
		pl.tilt += pl.tilt_v * DT
		pl.angle = pl.home_angle + pl.tilt
		pl.scale = move_toward(pl.scale, pl.target_scale, DT * 1.5 * maxf(1.0, pl.scale))
		if pl.shake_t > 0.0:
			pl.shake_t -= DT
			if pl.shake_t <= 0.0:
				pl.gone_t = 4.0
				_event("vanish", pl.pos, 1)
		elif pl.gone_t > 0.0:
			pl.gone_t -= DT
			if pl.gone_t <= 0.0:
				_event("vanish", pl.pos, 0)
	_collide_platforms()
	for pl in platforms:
		var far := pl.reach()
		if pl.pos.x < -OUT_SIDE - far or pl.pos.x > WORLD.x + OUT_SIDE + far \
				or pl.pos.y < -OUT_TOP - far or pl.pos.y > WORLD.y + 300.0 + far:
			pl.dead = true
	platforms = platforms.filter(func(pl: Platform) -> bool: return not pl.dead)


## Deux plateformes ne se chevauchent jamais : elles se repoussent, la plus
## petite cède le plus. Leur place de repos suit, sinon elles forceraient sans fin.
func _collide_platforms() -> void:
	for _pass in 2:
		var touched := false
		for i in platforms.size():
			var a := platforms[i]
			if not a.solid():
				continue
			var a_reach := a.reach()
			for j in range(i + 1, platforms.size()):
				var b := platforms[j]
				var reach := a_reach + b.reach()
				if a.pos.distance_squared_to(b.pos) >= reach * reach or not b.solid():
					continue
				var hit := _overlap(a, b)
				if hit.is_empty():
					continue
				touched = true
				_separate(a, b, hit[0], hit[1], hit[2])
		if not touched:
			return


func _separate(a: Platform, b: Platform, n: Vector2, depth: float, at: Vector2) -> void:
	var share := b.area() / (a.area() + b.area())
	# Une plateforme qui réapparaît dans une autre s'en dégage vite, sans sauter d'un coup.
	var step := minf(depth, 12.0) + maxf(0.0, depth - 12.0) * 0.25
	a.shift(-n * step * share)
	b.shift(n * step * (1.0 - share))
	# Places de repos encore trop proches : elles s'écartent en douceur.
	var strain := (b.pos - a.pos - b.home + a.home).dot(n)
	if strain > 0.0:
		a.home -= n * strain * 0.06 * share
		b.home += n * strain * 0.06 * (1.0 - share)
	var closing := (a.vel - b.vel).dot(n)
	if closing <= 0.0:
		return
	if closing > 260.0:
		_event("thud", at, 0)
	a.push(at, -n * closing * 1.35 * share)
	b.push(at, n * closing * 1.35 * (1.0 - share))
	if a.by_t > b.by_t:
		b.by = a.by
		b.by_t = a.by_t
	elif b.by_t > 0.0:
		a.by = b.by
		a.by_t = b.by_t


## [direction de a vers b, profondeur, point de contact], ou vide sans contact.
func _overlap(a: Platform, b: Platform) -> Array:
	var gap := a.rad() + b.rad()
	var between := b.pos - a.pos
	var best := -INF
	var axis := Vector2.UP
	# Axes séparateurs des deux noyaux, sans compter les arrondis.
	for turn: float in [a.angle, a.angle + PI / 2, b.angle, b.angle + PI / 2]:
		var n := Vector2.from_angle(turn)
		var d := between.dot(n)
		if d < 0.0:
			n = -n
			d = -d
		for o: Platform in [a, b]:
			var dir := Vector2.from_angle(o.angle)
			d -= (absf(dir.dot(n)) * o.half + absf(dir.cross(n)) * o.tall) * o.scale
		if d > best:
			best = d
			axis = n
	if best >= gap:
		return []
	if best <= 0.0:
		return [axis, gap - best, a.core_point(b.pos).lerp(b.core_point(a.pos), 0.5)]
	# Noyaux disjoints : la plus courte distance part forcément d'un coin.
	var near := INF
	var from := Vector2.ZERO
	var to := Vector2.ZERO
	for v in a.corners():
		var c := b.core_point(v)
		if v.distance_to(c) < near:
			near = v.distance_to(c)
			from = v
			to = c
	for v in b.corners():
		var c := a.core_point(v)
		if v.distance_to(c) < near:
			near = v.distance_to(c)
			from = c
			to = v
	if near >= gap:
		return []
	return [(to - from).normalized(), gap - near, from.lerp(to, 0.5)]


## Coincé entre sa plateforme et une autre : poussé si possible, écrasé sinon.
func _squeeze(p: Player) -> void:
	if _digs(p) or p.is_protected():
		return
	for pl in platforms:
		if pl == p.plat or not pl.solid():
			continue
		var depth := p.radius() - pl.distance(p.pos)
		if depth <= 0.5:
			continue
		var n := pl.normal_at(p.pos)
		# Un géant soulève le terrain au lieu de se faire aplatir.
		var strength := smoothstep(1.3, 2.6, p.scale)
		pl.shift(-n * depth * strength)
		p.pos = p.plat.snap(p.pos + n * depth * (1.0 - strength), p.radius())
		p.normal = p.plat.normal_at(p.pos)
		if pl.distance(p.pos) < p.radius() * CRUSH and p.normal.dot(n) < -0.3:
			var by := pl.by if pl.by_t > 0.0 else p.plat.by if p.plat.by_t > 0.0 else 0
			_event("squash", p.pos, p.owner_id)
			kill(p, by, SQUASHED)
			return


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
	if speed != 0.0:
		pl = _climb(p, tangent * signf(speed))
		tangent = Vector2(-p.normal.y, p.normal.x)
	if jump and p.jump_buffer > 0.0:
		p.jump_buffer = 0.0
		p.vel += p.normal * JUMP_SPEED + tangent * signf(speed) * maxf(absf(speed), WALK_SPEED) * 0.8
		p.plat = null
		pl.push(p.pos, -p.normal * 60.0 * p.scale)
		_event("jump", p.pos, 0, p)


## En marchant contre une autre plateforme, on passe dessus sans changer de sens.
func _climb(p: Player, way: Vector2) -> Platform:
	for pl in platforms:
		if pl == p.plat or not pl.solid() or pl.distance(p.pos) >= p.radius():
			continue
		if way.dot(pl.normal_at(p.pos)) < -0.02:
			p.plat = pl
			p.pos = pl.snap(p.pos, p.radius())
			p.normal = pl.normal_at(p.pos)
			break
	return p.plat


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
			_event("land", p.pos - n * p.radius(), 0, p)
		pl.push(p.pos, p.vel * 0.06 * minf(p.scale, 10.0))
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
			if _eat(a, b) or _eat(b, a):
				continue
			if diff.length_squared() >= reach * reach:
				continue
			# Évalué avant de tuer : deux dashs qui se croisent s'annulent… dans la mort.
			var a_kills := _is_lethal(a, b)
			var b_kills := _is_lethal(b, a)
			if (a_kills or b_kills) and spares(a.owner_id, b):
				continue  # Une attaque traverse les alliés.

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


## Contact mesuré sur la forme dessinée, large et plate : au sol, un petit collé à un géant
## est loin de son centre.
func _bite(big: Player, small: Player) -> bool:
	var diff := (small.pos - big.pos).rotated(-big.normal.angle() - PI / 2)
	var reach := big.radius() + small.radius()
	return pow(diff.x / (reach * 1.1 + EAT_REACH), 4.0) + pow(diff.y / (reach + EAT_REACH), 4.0) < 1.0


## Deux fois plus gros : on gobe l'autre au passage, sauf s'il est en pleine attaque.
func _eat(big: Player, small: Player) -> bool:
	if big.scale < small.scale * EAT_RATIO * 0.99 or not _bite(big, small) or small.is_protected() or big.gone_t > 0.0 \
			or spares(big.owner_id, small) or _is_lethal(small, big):
		return false
	_event("gulp", small.pos, [big.id, small.owner_id])
	kill(small, big.owner_id, EATEN)
	return true


## Projette un joueur en retenant qui l'a poussé.
func _shove(p: Player, vel: Vector2, by: int, replace := false) -> void:
	if spares(by, p):
		return
	p.plat = null
	p.vel = vel if replace else p.vel + vel
	if by != 0 and by != p.owner_id:
		p.hit_by = by
		p.hit_t = BLAME_TIME


func nearest_enemy(pos: Vector2, owner: int) -> Player:
	var best: Player = null
	for p in players:
		if p.present() and not allied(p.owner_id, owner) and p.invisible_t <= 0.0:
			if best == null or pos.distance_squared_to(p.pos) < pos.distance_squared_to(best.pos):
				best = p
	return best


## who : celui qui fait ce bruit. Sert à ne pas le trahir quand il est caché (voir snapshot.gd).
func _event(name: String, pos: Vector2, value: Variant, who: Player = null) -> void:
	events.append([name, pos, value, who])


func _new_id() -> int:
	_next_id += 1
	return _next_id
