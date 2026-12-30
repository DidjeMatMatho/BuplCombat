extends RefCounted
## Adversaire simple : suffisant pour s'entraîner seul ou compléter une partie.

const Abilities = preload("res://game/abilities.gd")
const Sim = preload("res://game/sim.gd")

var _move := Vector2.ZERO
var _think_t := 0.0
var _aim_error := 0.0
var _jump_t := 0.0


func think(sim: Sim, me: Sim.Player) -> Dictionary:
	var target := sim._nearest_enemy(me.pos, me.id)
	var buttons := 0
	_think_t -= Sim.DT
	_jump_t -= Sim.DT
	if _think_t <= 0.0:
		_think_t = randf_range(0.25, 0.7)
		_aim_error = randfn(0.0, 0.14)
		_move = Vector2([-1.0, 0.0, 1.0].pick_random(), 0.0)
		if target and randf() < 0.55:
			_move.x = signf(target.pos.x - me.pos.x)
		if me.plat and randf() < 0.35:
			_jump_t = 0.3
		if target and randf() < 0.25:
			buttons |= 2 << randi_range(0, Abilities.SLOTS - 1)

	# En l'air ou près de l'eau : viser la plateforme sûre la plus proche.
	if not me.plat or me.pos.y > sim.water - 130.0:
		var refuge := _refuge(sim, me)
		if refuge:
			_move.x = clampf((refuge.pos.x - me.pos.x) / 40.0, -1.0, 1.0)
		if me.plat and me.normal.y < -0.3 and _jump_t <= 0.0:
			_jump_t = 0.3
	# Sous une plateforme, remonter plutôt que sauter dans le vide.
	if me.plat and me.normal.y > -0.2:
		_jump_t = 0.0
		if _move.x == 0.0:
			_move.x = 1.0
	if _jump_t > 0.0:
		buttons |= Sim.BTN_JUMP

	var aim := me.aim
	if target:
		aim = (target.pos + Vector2(0, -20) - me.pos).angle() + _aim_error
	return {"move": _move, "aim": aim, "buttons": buttons}


func _refuge(sim: Sim, me: Sim.Player) -> Sim.Platform:
	var best: Sim.Platform = null
	var best_score := INF
	for pl in sim.platforms:
		if pl == me.plat or pl.pos.y > sim.water - 60.0:
			continue
		var score := absf(pl.pos.x - me.pos.x) + maxf(0.0, me.pos.y - pl.pos.y) * 1.5
		if score < best_score:
			best_score = score
			best = pl
	return best
