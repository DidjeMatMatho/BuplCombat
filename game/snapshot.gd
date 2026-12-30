extends RefCounted
## Instantané compact de la simulation, envoyé 60 fois par seconde.
## encode() et decode() doivent rester strictement symétriques.

const Abilities = preload("res://game/abilities.gd")
const Sim = preload("res://game/sim.gd")

const ALIVE := 1
const GROUNDED := 2
const ROCK := 4
const DASH := 8
const INVISIBLE := 16
const SHIELD := 32
const WALKING := 64


static func encode(sim: Sim) -> PackedByteArray:
	var b := StreamPeerBuffer.new()
	b.put_float(sim.time)
	b.put_float(sim.water)
	b.put_u8(sim.map_index)
	b.put_u8(sim.players.size())
	for p in sim.players:
		b.put_32(p.id)
		_put_pos(b, p.pos)
		_put_angle(b, p.normal.angle())
		_put_angle(b, p.aim)
		b.put_u8(clampi(roundi(p.scale * 80.0), 0, 255))
		var flags := 0
		if p.alive: flags |= ALIVE
		if p.plat: flags |= GROUNDED
		if p.rock_t > 0.0: flags |= ROCK
		if p.dash_t > 0.0: flags |= DASH
		if p.invisible_t > 0.0: flags |= INVISIBLE
		if p.shield_t > 0.0: flags |= SHIELD
		if p.plat and p.walk_sign != 0.0: flags |= WALKING
		b.put_u8(flags)
		for i in Abilities.SLOTS:
			b.put_u8(p.abilities[i])
			b.put_u8(ceili(p.cooldowns[i] / float(Abilities.LIST[p.abilities[i]]["cd"]) * 255.0))
	b.put_u8(sim.platforms.size())
	for pl in sim.platforms:
		b.put_u16(pl.id & 0xffff)
		_put_pos(b, pl.pos)
		_put_angle(b, pl.angle)
		b.put_u16(roundi(pl.half * pl.scale * 8.0))
		b.put_u16(roundi(pl.rad() * 8.0))
		b.put_u8(255 if pl.life == INF else clampi(roundi(pl.life * 20.0), 0, 254))
	var count := mini(sim.entities.size(), 255)
	b.put_u8(count)
	for i in count:
		var e := sim.entities[i]
		b.put_u16(e.id & 0xffff)
		b.put_u8(e.kind)
		b.put_32(e.owner)
		_put_pos(b, e.pos)
		_put_angle(b, e.vel.angle())
		b.put_u8(roundi(e.radius))
		b.put_u8(clampi(roundi(e.age * 30.0), 0, 255))
	return b.data_array


static func decode(bytes: PackedByteArray) -> Dictionary:
	var b := StreamPeerBuffer.new()
	b.data_array = bytes
	var out := {"time": b.get_float(), "water": b.get_float(), "map": b.get_u8()}
	var players: Array[Dictionary] = []
	for _i in b.get_u8():
		var p := {
			"id": b.get_32(), "pos": _get_pos(b), "normal": _get_angle(b),
			"aim": _get_angle(b), "scale": b.get_u8() / 80.0, "flags": b.get_u8(),
			"abilities": [], "cooldowns": [],
		}
		for _s in Abilities.SLOTS:
			p["abilities"].append(b.get_u8())
			p["cooldowns"].append(b.get_u8() / 255.0)
		players.append(p)
	var platforms: Array[Dictionary] = []
	for _i in b.get_u8():
		platforms.append({
			"id": b.get_u16(), "pos": _get_pos(b), "angle": _get_angle(b),
			"half": b.get_u16() / 8.0, "radius": b.get_u16() / 8.0, "life": b.get_u8(),
		})
	var entities: Array[Dictionary] = []
	for _i in b.get_u8():
		entities.append({
			"id": b.get_u16(), "kind": b.get_u8(), "owner": b.get_32(), "pos": _get_pos(b),
			"angle": _get_angle(b), "radius": float(b.get_u8()), "age": b.get_u8() / 30.0,
		})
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
