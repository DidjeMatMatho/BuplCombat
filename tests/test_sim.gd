extends SceneTree
## Tests sans affichage de la simulation :
##   godot --headless --path . --script res://tests/test_sim.gd

const Abilities = preload("res://game/abilities.gd")
const Bot = preload("res://game/bot.gd")
const Maps = preload("res://game/maps.gd")
const Sim = preload("res://game/sim.gd")
const Snapshot = preload("res://game/snapshot.gd")

var _failures := 0


func _init() -> void:
	seed(1234)
	_test_sanitize()
	_test_spawns()
	_test_walk_around()
	_test_jump_lands()
	_test_arrow_kills()
	_test_dash_kills_and_rock_resists()
	_test_revive()
	_test_every_ability_runs()
	_test_snapshot_round_trip()
	_test_bot_matches()
	print("ECHECS : %d" % _failures if _failures else "TOUS LES TESTS PASSENT")
	quit(1 if _failures else 0)


func _check(ok: bool, what: String) -> void:
	print(("ok     " if ok else "ECHEC  ") + what)
	if not ok:
		_failures += 1


## Deux joueurs face à face sur la grande plateforme de la première arène.
func _duel(first: Array, second := [Abilities.MINE, Abilities.GROW, Abilities.GUST]) -> Sim:
	var sim := Sim.new()
	sim.setup(0, [{"id": 1, "abilities": first}, {"id": 2, "abilities": second}])
	sim.time = Sim.START_DELAY
	for i in 2:
		var p := sim.players[i]
		p.shield_t = 0.0
		p.pos = Vector2(860 + i * 200, 700)
		p.plat = null
		sim._land_if_touching(p, true)
	_run(sim, 30)
	return sim


func _run(sim: Sim, ticks: int, inputs := {}) -> void:
	for i in ticks:
		sim.step(inputs)


func _press(sim: Sim, id: int, button: int, aim := 0.0) -> void:
	sim.step({id: {"move": Vector2.ZERO, "aim": aim, "buttons": button}})


func _test_sanitize() -> void:
	_check(Abilities.sanitize([5, 5, 99, -1, "x"]) == ([5, 0, 1] as Array[int]),"pouvoirs invalides corrigés")


func _test_spawns() -> void:
	for m in Maps.LIST.size():
		var roster := []
		for i in 12:
			roster.append({"id": i + 1, "abilities": Abilities.random_set()})
		var sim := Sim.new()
		sim.setup(m, roster)
		_run(sim, 200)
		_check(sim.alive_players().size() == 12, "12 départs sûrs sur « %s »" % Maps.LIST[m]["name"])


func _test_walk_around() -> void:
	var sim := _duel([0, 1, 2])
	sim.remove_player(2)
	var p := sim.players[0]
	var upside_down := false
	var back_on_top := false
	for i in 400:
		sim.step({1: {"move": Vector2.RIGHT, "aim": 0.0, "buttons": 0}})
		upside_down = upside_down or p.normal.y > 0.9
		back_on_top = back_on_top or (upside_down and p.normal.y < -0.9)
	_check(p.alive and upside_down and back_on_top, "tour complet d'une plateforme en gardant « droite »")


func _test_jump_lands() -> void:
	var sim := _duel([0, 1, 2])
	var p := sim.players[0]
	# À l'écart de la plateforme du dessus, sous laquelle on s'accrocherait.
	p.pos.x = 730.0
	_run(sim, 1)
	var start := p.pos.y
	_press(sim, 1, Sim.BTN_JUMP)
	var top := start
	for i in 120:
		sim.step({1: {"move": Vector2.ZERO, "aim": 0.0, "buttons": Sim.BTN_JUMP}})
		top = minf(top, p.pos.y)
	_check(start - top > 180.0 and p.plat != null and absf(p.pos.y - start) < 15.0,
			"saut de %d px puis retour au sol" % (start - top))


func _test_arrow_kills() -> void:
	var sim := _duel([Abilities.ARROW, 0, 1])
	_press(sim, 1, 2, -0.03)
	_run(sim, 30)
	_check(sim.players[0].alive and not sim.players[1].alive, "la flèche tue la cible, pas le tireur")


func _test_dash_kills_and_rock_resists() -> void:
	var sim := _duel([Abilities.DASH, 1, 2])
	_press(sim, 1, 2, 0.0)
	_run(sim, 15)
	_check(not sim.players[1].alive and sim.players[0].alive, "le dash tue")
	sim = _duel([Abilities.DASH, 1, 2], [Abilities.ROCK, 1, 2])
	_press(sim, 2, 2)
	_press(sim, 1, 2, 0.0)
	_run(sim, 5)
	_check(sim.players[1].alive, "le rocher résiste au dash")


func _test_revive() -> void:
	var sim := _duel([Abilities.REVIVE, 1, 2])
	_press(sim, 1, 2)
	var p := sim.players[0]
	var totem := p.pos
	p.plat = null
	p.pos = Vector2(100, 2000)
	_run(sim, 2)
	_check(p.alive and p.pos.distance_to(totem) < 40.0, "résurrection au totem")
	p.plat = null
	p.pos = Vector2(100, 2000)
	_run(sim, 2)
	_check(not p.alive, "le totem ne sert qu'une fois")


func _test_every_ability_runs() -> void:
	for a in Abilities.LIST.size():
		var sim := _duel([a, (a + 1) % 14, (a + 2) % 14])
		_press(sim, 1, 2, -0.6)
		_check(sim.players[0].cooldowns[0] > 0.0, "utilisation : " + str(Abilities.LIST[a]["name"]))
		_run(sim, 400)


func _test_snapshot_round_trip() -> void:
	var sim := _duel([Abilities.GRENADE, Abilities.PLATFORM, 2])
	_press(sim, 1, 2 | 4, -1.0)
	var bytes := Snapshot.encode(sim)
	var d := Snapshot.decode(bytes)
	var same: bool = d["players"].size() == 2 and d["entities"].size() == 1 and d["platforms"].size() == 7
	same = same and (d["players"][1]["pos"] as Vector2).distance_to(sim.players[1].pos) < 0.2
	same = same and d["players"][0]["abilities"] == [Abilities.GRENADE, Abilities.PLATFORM, 2]
	same = same and (d["entities"][0]["pos"] as Vector2).distance_to(sim.entities[0].pos) < 0.2
	_check(same, "instantané encodé puis décodé à l'identique")


## Manches complètes à 12 bots : elles doivent se terminer et rester légères.
func _test_bot_matches() -> void:
	var worst_bytes := 0
	var ticks := 0
	var longest := 0.0
	var finished := 0
	var started := Time.get_ticks_usec()
	for m in 18:
		var sim := Sim.new()
		var bots := {}
		var roster := []
		for i in 12:
			roster.append({"id": i + 1, "abilities": Abilities.random_set()})
			bots[i + 1] = Bot.new()
		sim.setup(m % Maps.LIST.size(), roster)
		while sim.alive_players().size() > 1 and sim.time < 120.0:
			var inputs := {}
			for p in sim.alive_players():
				inputs[p.id] = bots[p.id].think(sim, p)
			sim.step(inputs)
			sim.events.clear()
			worst_bytes = maxi(worst_bytes, Snapshot.encode(sim).size())
			ticks += 1
		longest = maxf(longest, sim.time)
		if sim.alive_players().size() <= 1:
			finished += 1
	var ms := (Time.get_ticks_usec() - started) / 1000.0 / ticks
	_check(finished == 18, "18 manches de bots terminées (la plus longue : %.0f s)" % longest)
	_check(ms < 8.0, "%.2f ms par tick à 12 joueurs (budget 16,6)" % ms)
	_check(worst_bytes < 1392, "plus gros instantané : %d octets (un seul paquet UDP)" % worst_bytes)
