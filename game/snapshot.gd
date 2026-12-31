extends RefCounted
## Instantané compact de la simulation, envoyé 60 fois par seconde.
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
const NOBODY := 255
const SPENT := 2.0              ## Recharge d'un pouvoir déjà utilisé pour toute la manche.


static func encode(sim: Sim) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_float(sim.time)
	b.put_float(sim.water)
	b.put_u8(sim.map_index)
	b.put_u8(sim.mod)
	b.put_u8(clampi(ceili(sim.freeze_t * 20.0), 0, 255))
	b.put_32(sim.freeze_owner)
	var index := {}
	b.put_u8(sim.players.size())
	for p in sim.players:
		if not p.is_clone():
			index[p.id] = index.size()
		b.put_32(p.id)
		b.put_32(p.owner_id)
		_put_pos(b, p.pos)
		_put_angle(b, p.normal.angle())
		_put_angle(b, p.aim)
		b.put_half(p.scale)
		var flags := 0
		if p.alive: flags |= ALIVE
		if p.plat: flags |= GROUNDED
		if p.invisible_t > 0.0: flags |= INVISIBLE
		if p.shield_t > 0.0: flags |= SHIELD
		if p.plat and p.walk_sign != 0.0: flags |= WALKING
		if p.gone_t > 0.0: flags |= GONE
		if p.phase == 1: flags |= PHASE
		if p.hook: flags |= ROPED
		b.put_u8(flags)
		b.put_u8((p.act + 1) | (p.act_slot << 6))
		b.put_u8(clampi(roundi(p.charge * 255.0), 0, 255))
		if p.act == Abilities.BEAM:
			_put_pos(b, p.point)
		elif p.act == Abilities.PLATFORM and p.built:
			_put_pos(b, Vector2(p.built.half, p.built.tall) * p.built.scale + Vector2.ONE * p.built.rad())
		elif p.hook:
			_put_pos(b, p.hook.pos)
		if p.is_clone():
			continue
		for i in Abilities.SLOTS:
			b.put_u8(p.abilities[i])
			var left := p.cooldowns[i]
			b.put_u8(255 if is_inf(left) else clampi(ceili(left / float(Abilities.LIST[p.abilities[i]]["cd"]) * 254.0), 0, 254))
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
	var count := mini(sim.entities.size(), 255)
	b.put_u8(count)
	for i in count:
		var e := sim.entities[i]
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
			"id": b.get_32(), "owner": b.get_32(), "pos": _get_pos(b), "normal": _get_angle(b),
			"aim": _get_angle(b), "scale": b.get_half(), "flags": b.get_u8(),
			"act": b.get_u8(), "charge": b.get_u8() / 255.0, "point": Vector2.ZERO,
			"abilities": [], "cooldowns": [],
		}
		p["slot"] = p["act"] >> 6
		p["act"] = (p["act"] & 63) - 1
		if p["act"] in [Abilities.BEAM, Abilities.PLATFORM] or p["flags"] & ROPED:
			p["point"] = _get_pos(b)
		if p["id"] == p["owner"]:
			ids.append(p["id"])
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
