extends RefCounted
## Adversaire simple : suffisant pour s'entraîner seul ou compléter une partie.

const Abilities = preload("res://game/abilities.gd")
const Sim = preload("res://game/sim.gd")

## Durée de maintien de la touche, par pouvoir (sinon un simple appui).
const HOLD := {
	Abilities.GRENADE: 0.45, Abilities.BOW: 0.4, Abilities.BLINK_GUN: 0.35, Abilities.GROWTH: 0.3,
	Abilities.SHRINK: 0.35, Abilities.SMOKE: 0.4, Abilities.DUPLICATOR: 0.3, Abilities.MISSILE: 1.6,
	Abilities.TIME_STOP: 9.3, Abilities.PLATFORM: 1.8, Abilities.ROLL: 1.1, Abilities.METEOR: 0.7,
	Abilities.THROW: 0.5, Abilities.PUSH: 0.9, Abilities.DRILL: 1.1, Abilities.GRAPPLE: 0.7,
	Abilities.BEAM: 2.6, Abilities.MAGNET: 1.3,
}
## Erreur de visée et envie de tirer, par niveau : facile, normal, difficile.
const ERROR: Array[float] = [0.3, 0.14, 0.05]
const EAGER: Array[float] = [0.14, 0.27, 0.45]

var level := 1
var _move := Vector2.ZERO
var _think_t := 0.0
var _aim_error := 0.0
var _jump_t := 0.0
var _hold_t := 0.0
var _hold_bit := 0


func think(sim: Sim, me: Sim.Player) -> Dictionary:
	var target := sim.nearest_enemy(me.pos, me.id)
	var buttons := 0
	_think_t -= Sim.DT
	_jump_t -= Sim.DT
	_hold_t -= Sim.DT
	if _hold_t > 0.0:
		buttons |= _hold_bit
	if _think_t <= 0.0:
		_think_t = randf_range(0.25, 0.7)
		_aim_error = randfn(0.0, ERROR[level])
		_move = Vector2([-1.0, 0.0, 1.0].pick_random(), 0.0)
		if target and randf() < 0.55:
			_move.x = signf(target.pos.x - me.pos.x)
		if me.plat and randf() < 0.35:
			_jump_t = 0.3
		if target and _hold_t < -0.1 and randf() < EAGER[level]:
			_use(me, randi_range(0, Abilities.SLOTS - 1), target)

	# En l'air ou près de l'eau : viser la plateforme sûre la plus proche.
	if not me.plat or me.pos.y > sim.water - 130.0:
		var refuge := _refuge(sim, me)
		if refuge:
			_move.x = clampf((refuge.pos.x - me.pos.x) / 40.0, -1.0, 1.0)
		if me.plat and me.normal.y < -0.3 and _jump_t <= 0.0:
			_jump_t = 0.3
	# Un trou noir ne pardonne pas : on s'en éloigne en priorité.
	for e in sim.entities:
		if e.kind == Sim.Kind.HOLE and e.pos.distance_to(me.pos) < Sim.HOLE_RANGE * 0.9 * e.radius / 26.0:
			_move.x = 1.0 if me.pos.x > e.pos.x else -1.0
			if me.plat and me.normal.y < -0.3 and _jump_t <= 0.0 and randf() < 0.05:
				_jump_t = 0.3
	# Sous une plateforme, remonter plutôt que sauter dans le vide.
	if me.plat and me.normal.y > -0.2:
		_jump_t = 0.0
		if _move.x == 0.0:
			_move.x = 1.0
	if _jump_t > 0.0:
		buttons |= Sim.BTN_JUMP

	var aim := me.aim
	var reach := 300.0
	if target:
		var to := target.pos + Vector2(0, -20) - me.pos
		aim = to.angle() + _aim_error
		reach = to.length()
	return {"move": _move, "aim": aim, "reach": reach, "buttons": buttons}


func _use(me: Sim.Player, slot: int, target: Sim.Player) -> void:
	var ability := me.abilities[slot]
	if me.cooldowns[slot] > 0.0:
		return
	# Au-dessus du vide, ces pouvoirs sont suicidaires.
	if ability in [Abilities.ROLL, Abilities.DRILL, Abilities.METEOR] and absf(target.pos.x - me.pos.x) > 520.0:
		return
	_hold_bit = 2 << slot
	_hold_t = HOLD.get(ability, 0.05)


func _refuge(sim: Sim, me: Sim.Player) -> Sim.Platform:
	var best: Sim.Platform = null
	var best_score := INF
	for pl in sim.platforms:
		if pl == me.plat or not pl.solid() or pl.pos.y > sim.water - 60.0:
			continue
		var score := absf(pl.pos.x - me.pos.x) + maxf(0.0, me.pos.y - pl.pos.y) * 1.5
		if score < best_score:
			best_score = score
			best = pl
	return best
