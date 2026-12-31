extends RefCounted
## Instantané compact de la simulation, envoyé 60 fois par seconde.
## Chaque joueur reçoit le sien, limité à ce que son écran montre : un client modifié
## ne peut pas lire ce qu'on ne lui envoie pas.
## encode() et decode() doivent rester strictement symétriques.

const Abilities = preload("res://game/abilities.gd")
const Sim = preload("res://game/sim.gd")

const ALIVE := 1
const GROUNDED := 2
const INVISIBLE := 4
const SHIELD := 8
const WALKING := 16
const GONE := 32
const PHASE := 64               ## Seconde étape d'un pouvoir (rayon allumé, plongée…).
const ROPED := 128
const HIDDEN := 256             ## Le destinataire ne le voit pas : ni position, ni visée.
const PRIVATE := 512            ## Suivi des pouvoirs et recharges, que leur propriétaire seul reçoit.
const NOBODY := 255
const SPENT := 2.0              ## Recharge d'un pouvoir déjà utilisé pour toute la manche.
const EVERYTHING := 0           ## Destinataire fictif qui voit tout, pour les tests.
## Bruits et poussières qui trahiraient quelqu'un qu'on ne voit pas.
const QUIET: Array[String] = ["jump", "land", "emote", "charge", "rock"]
## Petits objets que la fumée recouvre, et la place que prend leur dessin.
const COVERED := {Sim.Kind.GRENADE: 1.6, Sim.Kind.SMOKE: 1.6, Sim.Kind.BOULDER: 1.4}


## Ce qui est commun à tous les destinataires, calculé une fois par instant.
static func prepare(sim: Sim) -> Dictionary:
	var centers := PackedVector2Array()
	var radii := PackedFloat32Array()
	# De nuit, chacun porte une lumière qui se voit à travers la fumée.
	if sim.mod != Sim.Mod.NIGHT:
		for e in sim.entities:
			if e.kind == Sim.Kind.CLOUD and e.gone_t <= 0.0 and e.age > 0.34:
				centers.append(e.pos)
				radii.append(e.radius)
	var clouds := [] if centers.is_empty() else [centers, radii]
	var smoked := {}
	for p in sim.players:
		if not clouds.is_empty() and _covered(clouds, p.pos, _outline(p)):
			smoked[p.id] = true
	return {"smoked": smoked, "world": _encode_world(sim, clouds)}


## Place que prend un joueur à l'écran. Infinie si son pouvoir dépasse forcément de la fumée.
static func _outline(p: Sim.Player) -> float:
	if p.hook:
		return INF
	if p.act in [Abilities.BOW, Abilities.GRENADE, Abilities.SMOKE]:
		return p.radius() + 34.0
	if p.act >= 0 and p.act != Abilities.ROCK:
		return INF
	return p.radius() + (15.0 if p.shield_t > 0.0 else 6.0)


## clouds : [centres, rayons]. Vrai si le cercle donné est entièrement sous la fumée.
static func _covered(clouds: Array, pos: Vector2, reach: float) -> bool:
	if reach == INF:
		return false
	var centers: PackedVector2Array = clouds[0]
	var radii: PackedFloat32Array = clouds[1]
	var near := PackedInt32Array()
	for i in centers.size():
		var far := radii[i] + reach
		if centers[i].distance_squared_to(pos) < far * far:
			near.append(i)
	if near.is_empty():
		return false
	for i in 9:
		var at := pos + Vector2.from_angle(i * TAU / 8.0) * (reach if i < 8 else 0.0)
		var under := false
		for k in near:
			if centers[k].distance_squared_to(at) < radii[k] * radii[k]:
				under = true
				break
		if not under:
			return false
	return true


## Vrai si rien de ce joueur ne doit parvenir à ce destinataire.
static func hides(p: Sim.Player, viewer: int, common: Dictionary) -> bool:
	if viewer == EVERYTHING or p.owner_id == viewer:
		return false
	if not p.alive or p.gone_t > 0.0:
		return true
	if p.invisible_t > 0.0:
		# Ces pouvoirs crachent du feu ou de la terre, ou posent un bloc : on voit d'où ça vient.
		return not (p.act in [Abilities.DRILL, Abilities.PUSH, Abilities.PLATFORM] or (p.act == Abilities.METEOR and p.phase == 1))
	return common["smoked"].has(p.id)


## Les événements de cet instant, sans ceux qui trahiraient un joueur caché.
static func events_for(sim: Sim, viewer: int, common: Dictionary) -> Array:
	var out := []
	for e: Array in sim.events:
		var who: Sim.Player = e[3]
		var at: Vector2 = e[1]
		if who and hides(who, viewer, common):
			if e[0] in QUIET:
				continue
			if e[0] == "beam":
				at = who.point  # On entend le rayon là où il frappe, pas d'où il part.
		out.append([e[0], at, e[2]])
	return out


## viewer : joueur à qui l'instantané est destiné. Il ne contient que ce que son écran montre.
static func encode(sim: Sim, viewer: int, common := {}) -> PackedByteArray:
	if common.is_empty():
		common = prepare(sim)
	var b := StreamPeerBuffer.new()
	b.put_float(sim.time)
	b.put_float(sim.water)
	b.put_u8(sim.map_index)
	b.put_u8(sim.mod)
	b.put_u8(clampi(ceili(sim.freeze_t * 20.0), 0, 255))
	b.put_32(sim.freeze_owner)
	var sent := sim.players.filter(func(p: Sim.Player) -> bool: return not (p.is_clone() and hides(p, viewer, common)))
	b.put_u8(sent.size())
	for p: Sim.Player in sent:
		b.put_32(p.id)
		b.put_32(p.owner_id)
		if hides(p, viewer, common):
			_put_hidden(b, p)
			continue
		var own := not p.is_clone() and (viewer == EVERYTHING or p.id == viewer)
		var flags := 0
		if p.alive: flags |= ALIVE
		if p.plat: flags |= GROUNDED
		if p.invisible_t > 0.0 and p.act != Abilities.PLATFORM: flags |= INVISIBLE
		if p.shield_t > 0.0: flags |= SHIELD
		if p.plat and p.walk_sign != 0.0: flags |= WALKING
		if p.gone_t > 0.0: flags |= GONE
		if p.phase == 1: flags |= PHASE
		if p.hook: flags |= ROPED
		if own: flags |= PRIVATE
		b.put_u16(flags)
		_put_pos(b, p.pos)
		_put_angle(b, p.normal.angle())
		_put_angle(b, p.aim)
		b.put_half(p.scale)
		b.put_u8((p.act + 1) | ((p.act_slot if own else 0) << 6))
		b.put_u8(clampi(roundi(p.charge * 255.0), 0, 255))
		if p.act == Abilities.BEAM:
			_put_pos(b, p.point)
		elif p.act == Abilities.PLATFORM and p.built:
			_put_pos(b, Vector2(p.built.half, p.built.tall) * p.built.scale + Vector2.ONE * p.built.rad())
		elif p.act == Abilities.PLATFORM:
			_put_pos(b, Vector2.ZERO)
		elif p.hook:
			_put_pos(b, p.hook.pos)
		if not own:
			continue
		for i in Abilities.SLOTS:
			b.put_u8(p.abilities[i])
			var left := p.cooldowns[i]
			b.put_u8(255 if is_inf(left) else clampi(ceili(left / float(Abilities.LIST[p.abilities[i]]["cd"]) * 254.0), 0, 254))
	b.put_data(common["world"])
	return b.data_array


## D'un joueur caché, on dit seulement s'il est en vie. Un invisible qui tire au rayon ou
## arrête le temps s'entend, sans qu'on sache d'où.
static func _put_hidden(b: StreamPeerBuffer, p: Sim.Player) -> void:
	var act := -1
	if p.alive and p.gone_t <= 0.0 and (p.act == Abilities.TIME_STOP or (p.act == Abilities.BEAM and p.phase == 1)):
		act = p.act
	b.put_u16(HIDDEN | (ALIVE if p.alive else 0) | (PHASE if act == Abilities.BEAM else 0))
	b.put_u8(act + 1)
	b.put_u8(clampi(roundi(p.charge * 255.0), 0, 255) if act >= 0 else 0)
	if act == Abilities.BEAM:
		_put_pos(b, p.point)


static func _encode_world(sim: Sim, clouds: Array) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	var index := {}
	for p in sim.players:
		if not p.is_clone():
			index[p.id] = index.size()
	b.put_u8(sim.platforms.size())
	for pl in sim.platforms:
		b.put_u16(pl.id & 0xffff)
		_put_pos(b, pl.pos)
		_put_angle(b, pl.angle)
		b.put_half(pl.half * pl.scale)
		b.put_half(pl.tall * pl.scale)
		b.put_half(pl.rad())
		b.put_u8((1 if pl.made_by != 0 else 0) | (2 if pl.shake_t > 0.0 else 0) | (4 if pl.gone_t > 0.0 else 0) \
				| (8 if pl.building else 0))
	var seen := sim.entities
	if not clouds.is_empty():
		seen = seen.filter(func(e: Sim.Entity) -> bool:
			return not (COVERED.has(e.kind) and _covered(clouds, e.pos, e.radius * COVERED[e.kind])))
	var count := mini(seen.size(), 255)
	b.put_u8(count)
	for i in count:
		var e := seen[i]
		b.put_u16(e.id & 0xffff)
		b.put_u8(e.kind | (64 if e.phase == 1 else 0) | (128 if e.gone_t > 0.0 else 0))
		b.put_u8(index.get(e.owner, NOBODY))
		_put_pos(b, e.pos)
		b.put_u8(roundi(wrapf(e.vel.angle(), 0.0, TAU) / TAU * 255.0))
		b.put_half(e.radius)
		b.put_u8(clampi(roundi(e.age * 30.0), 0, 255))
		if e.kind == Sim.Kind.COIL:
			b.put_u16(e.link & 0xffff)
	return b.data_array


static func decode(bytes: PackedByteArray) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var out := {
		"time": b.get_float(), "water": b.get_float(), "map": b.get_u8(), "mod": b.get_u8(),
		"freeze": b.get_u8() / 20.0, "freeze_owner": b.get_32(),
	}
	var players: Array[Dictionary] = []
	var ids: Array[int] = []
	for _i in b.get_u8():
		var p := {
			"id": b.get_32(), "owner": b.get_32(), "flags": b.get_u16(), "pos": Vector2.ZERO, "normal": -PI / 2,
			"aim": 0.0, "scale": 1.0, "act": -1, "slot": 0, "charge": 0.0, "point": Vector2.ZERO,
			"abilities": [], "cooldowns": [],
		}
		if not p["flags"] & HIDDEN:
			p["pos"] = _get_pos(b)
			p["normal"] = _get_angle(b)
			p["aim"] = _get_angle(b)
			p["scale"] = b.get_half()
		var act := b.get_u8()
		p["slot"] = act >> 6
		p["act"] = (act & 63) - 1
		p["charge"] = b.get_u8() / 255.0
		if p["act"] in [Abilities.BEAM, Abilities.PLATFORM] or p["flags"] & ROPED:
			p["point"] = _get_pos(b)
		if p["id"] == p["owner"]:
			ids.append(p["id"])
		if p["flags"] & PRIVATE:
			for _s in Abilities.SLOTS:
				p["abilities"].append(b.get_u8())
				var left := b.get_u8()
				p["cooldowns"].append(SPENT if left == 255 else left / 254.0)
		players.append(p)
	var platforms: Array[Dictionary] = []
	for _i in b.get_u8():
		platforms.append({
			"id": b.get_u16(), "pos": _get_pos(b), "angle": _get_angle(b),
			"half": b.get_half(), "tall": b.get_half(), "radius": b.get_half(), "flags": b.get_u8(),
		})
	var entities: Array[Dictionary] = []
	for _i in b.get_u8():
		var e := {"id": b.get_u16()}
		var kind := b.get_u8()
		e["kind"] = kind & 63
		e["phase"] = 1 if kind & 64 else 0
		e["gone"] = kind & 128 != 0
		var owner := b.get_u8()
		e["owner"] = ids[owner] if owner < ids.size() else 0
		e["pos"] = _get_pos(b)
		e["angle"] = b.get_u8() / 255.0 * TAU
		e["radius"] = b.get_half()
		e["age"] = b.get_u8() / 30.0
		e["link"] = b.get_u16() if e["kind"] == Sim.Kind.COIL else 0
		entities.append(e)
	out["players"] = players
	out["platforms"] = platforms
	out["entities"] = entities
	return out


## Précision de 1/8 de pixel sur 16 bits, soit ±4096 pixels.
static func _put_pos(b: StreamPeerBuffer, p: Vector2) -> void:
	b.put_16(clampi(roundi(p.x * 8.0), -32768, 32767))
	b.put_16(clampi(roundi(p.y * 8.0), -32768, 32767))


static func _get_pos(b: StreamPeerBuffer) -> Vector2:
	var x := b.get_16() / 8.0
	var y := b.get_16() / 8.0
	return Vector2(x, y)


static func _put_angle(b: StreamPeerBuffer, a: float) -> void:
	b.put_16(clampi(roundi(wrapf(a, -PI, PI) / PI * 32767.0), -32767, 32767))


static func _get_angle(b: StreamPeerBuffer) -> float:
	return b.get_16() / 32767.0 * PI
