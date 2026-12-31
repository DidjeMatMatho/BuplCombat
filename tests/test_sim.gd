extends SceneTree
## Tests sans affichage de la simulation :
##   godot --headless --path . --script res://tests/test_sim.gd
## Un seul groupe : ajouter  -- --part=base  (ou powers, rules, bots)

const Abilities = preload("res://game/abilities.gd")
const Bot = preload("res://game/bot.gd")
const Maps = preload("res://game/maps.gd")
const Sim = preload("res://game/sim.gd")
const Snapshot = preload("res://game/snapshot.gd")

const FIRE := 2                 ## Bouton du premier pouvoir.

var _failures := 0


func _init() -> void:
	seed(1234)
	var part := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--part="):
			part = a.get_slice("=", 1)
	if part in ["", "base"]:
		_test_sanitize()
		_test_spawns()
		_test_walk_around()
		_test_jump_lands()
		_test_snapshot_round_trip()
		_test_modifiers()
	if part in ["", "powers"]:
		_test_dash_and_rock()
		_test_bow()
		_test_explosives()
		_test_smoke_chain()
		_test_engine_and_push()
		_test_blink_gun()
		_test_resize()
		_test_spike()
		_test_grenade_fuse()
		_test_gust()
		_test_time_stop()
		_test_platform()
		_test_revive()
		_test_roll_and_meteor()
		_test_black_holes()
		_test_throw_and_magnet()
		_test_tesla()
		_test_teleport()
		_test_drill()
		_test_grapple()
		_test_beam()
		_test_duplicator()
		_test_every_ability_runs()
	if part in ["", "rules"]:
		_test_platforms_collide()
		_test_squash()
		_test_eat()
		_test_growth_is_uncapped()
		_test_leaving_the_map()
		_test_teams()
		_test_same_power_twice()
		_test_nothing_leaks()
	if part in ["", "bots"]:
		_test_bot_matches()
	print("ECHECS : %d" % _failures if _failures else "TOUS LES TESTS PASSENT")
	quit(1 if _failures else 0)


func _check(ok: bool, what: String) -> void:
	print(("ok     " if ok else "ECHEC  ") + what)
	if not ok:
		_failures += 1


## Deux joueurs face à face sur la grande plateforme de la première arène.
func _duel(first: int, second := Abilities.PUSH) -> Sim:
	var sim := Sim.new()
	sim.setup(0, [
		{"id": 1, "abilities": [first, Abilities.SMOKE if first != Abilities.SMOKE else Abilities.BOW, Abilities.GUST if first != Abilities.GUST else Abilities.BOW]},
		{"id": 2, "abilities": [second, Abilities.TIME_STOP if second != Abilities.TIME_STOP else Abilities.BOW, Abilities.DRILL if second != Abilities.DRILL else Abilities.BOW]}])
	sim.time = Sim.START_DELAY
	for i in 2:
		var p := sim.players[i]
		p.shield_t = 0.0
		p.cooldowns.fill(0.0)
		_place(sim, p, Vector2(860 + i * 200, 700))
	_run(sim, 30)
	return sim


func _place(sim: Sim, p: Sim.Player, at: Vector2) -> void:
	p.pos = at
	p.plat = null
	p.vel = Vector2.ZERO
	for pl in sim.platforms:
		if pl.distance(at) < 90.0:
			p.pos = pl.snap(at, p.radius())
	sim._land_if_touching(p, true)


func _run(sim: Sim, ticks: int, inputs := {}) -> void:
	for i in ticks:
		sim.step(inputs)


## Maintient un bouton pendant ticks, puis le lâche.
func _use(sim: Sim, id: int, aim := 0.0, ticks := 1, move := Vector2.ZERO, button := FIRE) -> void:
	_run(sim, ticks, {id: {"move": move, "aim": aim, "buttons": button}})
	sim.step({id: {"move": move, "aim": aim, "buttons": 0}})


func _count(sim: Sim, kind: int) -> int:
	return sim.entities.filter(func(e: Sim.Entity) -> bool: return e.kind == kind).size()


# --- Base --------------------------------------------------------------------

func _test_sanitize() -> void:
	_check(Abilities.sanitize([5, 99, -1, "x"]) == ([5, 1, 2] as Array[int]), "pouvoirs invalides corrigés")
	_check(Abilities.sanitize([0, 0, 0]) == ([0, 0, 0] as Array[int]), "le hasard peut être pris trois fois")
	_check(Abilities.sanitize([17, 17, 17]) == ([17, 17, 17] as Array[int]), "le même pouvoir peut être pris trois fois")
	var fair := true
	for i in 200:
		var r := Abilities.roll([0, 5, 0])
		fair = fair and r[1] == 5 and r[0] != 0 and r[2] != 0 and r[0] != r[2] and r[0] != 5 and r[2] != 5
	_check(fair, "le hasard donne de vrais pouvoirs, sans doublon")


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
	var sim := _duel(1)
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
	var sim := _duel(1)
	var p := sim.players[0]
	# À l'écart de la plateforme du dessus, sous laquelle on s'accrocherait.
	p.pos.x = 730.0
	_run(sim, 1)
	var start := p.pos.y
	var top := start
	for i in 121:
		sim.step({1: {"move": Vector2.ZERO, "aim": 0.0, "buttons": Sim.BTN_JUMP}})
		top = minf(top, p.pos.y)
	_check(start - top > 180.0 and p.plat != null and absf(p.pos.y - start) < 15.0,
			"saut de %d px puis retour au sol" % (start - top))


func _test_snapshot_round_trip() -> void:
	var sim := _duel(Abilities.TESLA, Abilities.BEAM)
	_use(sim, 1)
	_run(sim, 80)
	_place(sim, sim.players[0], Vector2(760, 700))
	_use(sim, 1)
	_run(sim, 30, {2: {"move": Vector2.ZERO, "aim": -1.5, "buttons": FIRE}})
	sim._split_player(sim.players[0])
	var d := Snapshot.decode(Snapshot.encode(sim, Snapshot.EVERYTHING))
	var same: bool = d["players"].size() == 3 and d["entities"].size() == 2 and d["platforms"].size() == 6
	if same:
		same = (d["players"][1]["pos"] as Vector2).distance_to(sim.players[1].pos) < 0.2
		same = same and d["players"][0]["abilities"] == Array(sim.players[0].abilities)
		same = same and d["players"][1]["act"] == Abilities.BEAM
		same = same and (d["players"][1]["point"] as Vector2).distance_to(sim.players[1].point) < 0.2
		same = same and d["players"][2]["owner"] == 1 and d["players"][2]["id"] == sim.players[2].id
		same = same and d["entities"][0]["link"] == d["entities"][1]["id"] and d["entities"][1]["owner"] == 1
		same = same and (d["entities"][1]["pos"] as Vector2).distance_to(sim.entities[1].pos) < 0.2
	_check(same, "instantané encodé puis décodé à l'identique")


func _test_modifiers() -> void:
	for m in range(1, Sim.MODS.size()):
		var sim := Sim.new()
		sim.setup(0, [{"id": 1, "abilities": [1, 2, 3]}, {"id": 2, "abilities": [1, 2, 3]}], m)
		_run(sim, 60 * 6)
		var ok := true
		match m:
			Sim.Mod.GIANTS: ok = sim.players[0].scale > 1.5
			Sim.Mod.MINIS: ok = sim.players[0].scale < 0.7
			Sim.Mod.BOULDERS: ok = _count(sim, Sim.Kind.BOULDER) > 0
			Sim.Mod.TIDE: ok = sim.water < Sim.WATER_START
		_check(ok, "manche spéciale : " + str(Sim.MODS[m]["name"]))


# --- Pouvoirs ----------------------------------------------------------------

func _test_dash_and_rock() -> void:
	var sim := _duel(Abilities.DASH)
	_use(sim, 1)
	_run(sim, 15)
	_check(not sim.players[1].alive and sim.players[0].alive and sim.kills.get(1, 0) == 1, "le dash tue et compte une élimination")
	sim = _duel(Abilities.DASH, Abilities.ROCK)
	_use(sim, 2)
	_use(sim, 1)
	_run(sim, 5)
	_check(sim.players[1].alive, "le rocher résiste au dash")


func _test_bow() -> void:
	var sim := _duel(Abilities.BOW)
	_use(sim, 1, -0.03, 20)
	_run(sim, 30)
	_check(sim.players[0].alive and not sim.players[1].alive, "la flèche tue la cible, pas le tireur")
	sim = _duel(Abilities.BOW)
	_use(sim, 1, -PI / 2, 20)
	_run(sim, 40)
	_check(_count(sim, Sim.Kind.ARROW) == 1 and sim.entities[0].plat != null, "la flèche se plante dans le décor")


func _test_explosives() -> void:
	var sim := _duel(Abilities.GRENADE)
	_use(sim, 1, -0.1, 5)
	_run(sim, 178)
	_check(_count(sim, Sim.Kind.GRENADE) == 0 and not sim.players[1].alive, "la grenade explose et tue")
	sim = _duel(Abilities.MISSILE)
	_place(sim, sim.players[0], Vector2(730, 700))
	_run(sim, 25, {1: {"move": Vector2.ZERO, "aim": -PI / 2, "buttons": FIRE}})
	var m := sim.entities[0]
	_run(sim, 25, {1: {"move": Vector2.ZERO, "aim": PI, "buttons": FIRE}})
	_check(m.vel.x < -300.0, "le missile se pilote")
	sim = _duel(Abilities.MINE)
	_use(sim, 1, -1.2)
	_run(sim, 130)
	var waiting := _count(sim, Sim.Kind.MINE) == 1 and sim.alive_players().size() == 2
	sim.players[1].pos = sim.entities[0].pos + Vector2(80, -20)
	sim.players[1].plat = null
	_run(sim, 90)
	_check(waiting and _count(sim, Sim.Kind.MINE) == 0 and sim.alive_players().size() < 2, "la mine s'arme, poursuit et explose")


func _test_smoke_chain() -> void:
	var sim := _duel(Abilities.SMOKE)
	_use(sim, 1, 0.2, 10)
	_run(sim, 60)
	var clouds := _count(sim, Sim.Kind.CLOUD)
	_run(sim, 60 * 22)
	var lasting := _count(sim, Sim.Kind.CLOUD)
	sim._explode(sim.entities[0].pos, 30.0, 1, Abilities.GRENADE)
	_run(sim, 90)
	_check(clouds == 9 and lasting == 9, "la fumée tient plus de 22 s")
	_check( _count(sim, Sim.Kind.CLOUD) == 0, "la fumée s'embrase en chaîne")


func _test_engine_and_push() -> void:
	var sim := _duel(Abilities.ENGINE)
	var pl := sim.players[0].plat
	var before := pl.home
	_use(sim, 1)
	_run(sim, 340)
	_check(pl.home.y > before.y + 50.0 and _count(sim, Sim.Kind.ENGINE) == 0, "le moteur déplace la plateforme puis s'éteint")
	sim = _duel(Abilities.PUSH)
	pl = sim.players[0].plat
	before = pl.home
	_use(sim, 1, 0.0, 60, Vector2.UP)
	_check(pl.home.y < before.y - 200.0, "la poussée soulève la plateforme")


func _test_blink_gun() -> void:
	var sim := _duel(Abilities.BLINK_GUN)
	_use(sim, 1, 0.0, 5)
	var gone := sim.players[1].gone_t > 0.0
	_run(sim, 80)
	_check(gone and sim.players[1].gone_t <= 0.0 and sim.players[1].alive and sim.players[0].cooldowns[0] > 3.0, "l'éclipse retire puis rend un joueur")
	sim = _duel(Abilities.BLINK_GUN)
	var pl := sim.players[0].plat
	_use(sim, 1, PI / 2, 5)
	_run(sim, 70)
	gone = not pl.solid()
	_run(sim, 260)
	_check(gone and pl.solid(), "l'éclipse retire puis rend une plateforme")


func _test_resize() -> void:
	var sim := _duel(Abilities.GROWTH)
	_use(sim, 1, 0.0, 5)
	_run(sim, 40)
	_check(sim.players[1].scale > 1.4, "agrandir")
	sim = _duel(Abilities.SHRINK)
	_use(sim, 1, 0.0, 5)
	_run(sim, 40)
	_check(sim.players[1].scale < 0.7, "rétrécir")


func _test_spike() -> void:
	var sim := _duel(Abilities.SPIKE)
	var pl := sim.players[0].plat
	sim.players[1].plat = null
	_place(sim, sim.players[1], Vector2(860, pl.pos.y + 75))
	_use(sim, 1, 0.0)
	var under := sim.entities[0].pos.y > pl.pos.y
	_run(sim, 40)
	_check(under and sim.players[0].alive and not sim.players[1].alive, "la pique sort de l'autre côté et tue")


func _test_grenade_fuse() -> void:
	var sim := _duel(Abilities.GRENADE)
	_run(sim, 60, {1: {"move": Vector2.ZERO, "aim": -1.0, "buttons": FIRE}})
	var held := sim.entities[0].holder == sim.players[0] and sim.entities[0].age > 0.9
	_run(sim, 125, {1: {"move": Vector2.ZERO, "aim": -1.0, "buttons": FIRE}})
	_check(held and not sim.players[0].alive and sim.kills.is_empty(), "gardée trop longtemps, la grenade explose en main")


func _test_gust() -> void:
	var sim := _duel(Abilities.GUST)
	var pl := sim.players[0].plat
	var before := pl.pos.y
	_use(sim, 1)
	_run(sim, 12)
	_check(pl.pos.y > before + 40.0 and pl.home.y > before + 40.0, "le souffle repousse sa plateforme à l'opposé")


func _test_time_stop() -> void:
	var sim := _duel(Abilities.TIME_STOP, Abilities.BOW)
	_use(sim, 1, 0.0, 200)
	_check(sim.freeze_t <= 0.0 and sim.players[0].cooldowns[0] == 0.0, "lâcher annule l'arrêt du temps")
	_run(sim, 545, {1: {"move": Vector2.ZERO, "aim": 0.0, "buttons": FIRE}})
	var frozen := sim.freeze_t > 0.0
	var mine := sim.players[0].pos
	var theirs := sim.players[1].pos
	_run(sim, 30, {1: {"move": Vector2.LEFT, "aim": 0.0, "buttons": 0}, 2: {"move": Vector2.LEFT, "aim": 0.0, "buttons": 0}})
	_check(frozen and sim.players[0].pos.distance_to(mine) > 100.0 and sim.players[1].pos == theirs, "le temps s'arrête sauf pour son auteur")
	_run(sim, 700)
	_check(sim.freeze_t <= 0.0, "le temps reprend")


func _test_platform() -> void:
	var sim := _duel(Abilities.PLATFORM)
	var p := sim.players[0]
	p.plat = null
	p.pos = Vector2(1250, 560)
	sim.players[1].pos = Vector2(380, 560)
	var before := sim.platforms.size()
	_run(sim, 2, {1: {"move": Vector2.ZERO, "aim": 0.0, "reach": 10.0, "buttons": FIRE}})
	var pl := p.built
	var square := pl != null and pl.half == pl.tall and pl.half + pl.radius < 30.0
	# Le curseur reste fixe en bas à droite, le joueur suit le centre du rectangle.
	var cursor := Vector2(1330, 760)
	var clean := true
	for i in 150:
		var to := cursor - p.pos
		sim.step({1: {"move": Vector2.ZERO, "aim": to.angle(), "reach": to.length(), "buttons": FIRE}})
		clean = clean and _apart(sim)
	var reached := pl.distance(cursor) < 12.0
	_run(sim, 1)
	_check(square and reached and pl.tall > pl.half * 1.3, "la plateforme part d'un carré et pousse jusqu'au curseur")
	_check(clean and sim.platforms.size() == before + 1 and p.alive and p.act < 0 and not pl.building, "elle reste là, sans entrer dans les autres")


func _test_revive() -> void:
	var sim := _duel(Abilities.REVIVE)
	_use(sim, 1)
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


func _test_roll_and_meteor() -> void:
	var sim := _duel(Abilities.ROLL)
	_place(sim, sim.players[0], Vector2(740, 700))
	_run(sim, 5)
	sim.players[1].shield_t = 0.0
	# Élan pris vers la gauche puis demi-tour : on finit par rattraper la cible.
	_use(sim, 1, 0.0, 62, Vector2.RIGHT)
	_run(sim, 110)
	_check(not sim.players[1].alive, "la roulade écrase")
	sim = _duel(Abilities.METEOR)
	_place(sim, sim.players[1], Vector2(930, 700))
	_use(sim, 1, PI / 2, 25)
	_run(sim, 40)
	_check(sim.players[0].alive and sim.players[0].plat != null and not sim.players[1].alive, "le météore atterrit et son onde tue")


func _test_black_holes() -> void:
	var sim := _duel(Abilities.BLACK_HOLE)
	for i in 2:
		var h := sim._add_entity(Sim.Kind.HOLE, 1, Vector2(900 + i * 60, 120), 26.0)
		h.mass = 15.0
	_run(sim, 90)
	_check(_count(sim, Sim.Kind.HOLE) == 1 and sim.entities[0].mass >= 30.0, "les trous noirs fusionnent")
	sim = _duel(Abilities.BLACK_HOLE)
	_use(sim, 1, -PI / 2)
	_check(is_inf(sim.players[0].cooldowns[0]) and Snapshot.decode(Snapshot.encode(sim, Snapshot.EVERYTHING))["players"][0]["cooldowns"][0] == Snapshot.SPENT, "un seul trou noir par manche")
	sim = _field([[Vector2(900, 500), 100, 30], [Vector2(300, 900), 100, 30]])
	for p in sim.players:
		p.alive = false
	var hole := sim._add_entity(Sim.Kind.HOLE, 1, Vector2(900, 380), 26.0)
	hole.mass = Sim.HOLE_MASS
	_run(sim, 60 * 30)
	_check(not hole.dead and sim.platforms.size() < 2 and hole.radius > 30.0, "le trou noir reste, mange le décor et grossit")
	var speeds := []
	for mass: float in [Sim.HOLE_MASS, Sim.HOLE_MASS * 4.0]:
		sim = _field([])
		var q := sim.players[0]
		q.pos = Vector2(700, 400)
		var h := sim._add_entity(Sim.Kind.HOLE, 2, Vector2(1000, 400), 26.0)
		h.mass = mass
		h.age = 1.0
		_run(sim, 5)
		speeds.append(q.vel.x)
	_check(speeds[1] > speeds[0] * 1.8, "plus il est gros, plus il attire (%d contre %d)" % [speeds[1], speeds[0]])


func _test_throw_and_magnet() -> void:
	var sim := _duel(Abilities.THROW)
	_use(sim, 1, 0.0, 50)
	_run(sim, 25)
	_check(not sim.players[1].alive and sim.players[0].alive, "le bloc lancé tue")
	sim = _duel(Abilities.MAGNET)
	var g := sim._add_entity(Sim.Kind.BOULDER, 2, Vector2(860, 690) + Vector2(0, -160), 20.0)
	_run(sim, 60, {1: {"move": Vector2.ZERO, "aim": -PI / 2, "buttons": FIRE}})
	var caught := g.holder == sim.players[0]
	_run(sim, 2, {1: {"move": Vector2.ZERO, "aim": 0.0, "buttons": FIRE}})
	_use(sim, 1, 0.0, 1)
	_check(caught and g.holder == null and g.owner == 1 and g.vel.x > 800.0, "l'aimant attrape puis relance")


func _test_tesla() -> void:
	var sim := _duel(Abilities.TESLA)
	_place(sim, sim.players[0], Vector2(960, 700))
	_use(sim, 1)
	_run(sim, 70)
	_place(sim, sim.players[0], Vector2(1160, 700))
	_use(sim, 1)
	sim.players[0].pos = Vector2(300, 100)
	sim.players[0].plat = null
	_run(sim, 40)
	_check(not sim.players[1].alive, "l'éclair entre deux bobines tue")


func _test_teleport() -> void:
	var sim := _duel(Abilities.TELEPORT)
	var p := sim.players[0]
	_use(sim, 1)
	var marker := p.pos
	_run(sim, 5)
	_place(sim, p, Vector2(380, 590))
	_use(sim, 1)
	_check(p.pos.distance_to(marker) < 40.0 and p.cooldowns[0] > 2.5, "la balise ramène à son point")


func _test_drill() -> void:
	var sim := _duel(Abilities.DRILL)
	var p := sim.players[0]
	var pl := p.plat
	var inside := false
	for i in 40:
		sim.step({1: {"move": Vector2.ZERO, "aim": PI / 2, "buttons": FIRE}})
		inside = inside or pl.distance(p.pos) < -10.0
	_check(inside and p.pos.y > pl.pos.y, "la foreuse traverse la plateforme")


func _test_grapple() -> void:
	var sim := _duel(Abilities.GRAPPLE)
	var p := sim.players[0]
	var start := p.pos
	_run(sim, 60, {1: {"move": Vector2.ZERO, "aim": -PI / 2, "buttons": FIRE}})
	_check(p.pos.y < start.y - 150.0, "le grappin hisse vers le haut")
	_run(sim, 60)
	_check(p.hook == null and p.cooldowns[0] > 0.0, "le grappin se décroche au sol et se recharge")


func _test_beam() -> void:
	var sim := _duel(Abilities.BEAM)
	_use(sim, 1, 0.0, 45)
	_check(not sim.players[1].alive and sim.players[0].alive, "le rayon tue")
	sim = _duel(Abilities.BEAM)
	var p := sim.players[0]
	p.plat = null
	p.pos = Vector2(1200, 200)
	p.vel = Vector2(300, 500)
	_run(sim, 28, {1: {"move": Vector2.RIGHT, "aim": 0.0, "buttons": FIRE}})
	_check(p.act == Abilities.BEAM and p.pos.distance_to(Vector2(1200, 200)) < 1.0, "en l'air, la charge du rayon suspend le tireur")
	sim = _duel(Abilities.BEAM)
	sim.players[1].pos = Vector2(100, 100)
	var hole := sim._add_entity(Sim.Kind.HOLE, 2, sim.players[0].pos + Vector2(620, 0), 26.0)
	hole.mass = Sim.HOLE_MASS
	var before := hole.pos.x
	_run(sim, 60, {1: {"move": Vector2.ZERO, "aim": 0.0, "buttons": FIRE}})
	_check(hole.pos.x > before + 120.0, "le rayon pousse un trou noir")


func _test_duplicator() -> void:
	var sim := _duel(Abilities.DUPLICATOR)
	var middle := sim.players[1].pos.x
	_use(sim, 1, 0.0, 5)
	_run(sim, 3)
	var pair := [sim.players[1].pos.x - middle, sim.players[-1].pos.x - middle]
	_check(sim.players.size() == 3 and sim.alive_players().size() == 2, "un clone apparaît sans compter comme joueur")
	_check(absf(pair[0] + pair[1]) < 6.0 and absf(pair[0]) > 10.0, "mitose : les deux moitiés s'écartent du même endroit")
	_run(sim, 40)
	_check(is_equal_approx(sim.players[1].scale, 1.0) and is_equal_approx(sim.players[-1].scale, 1.0), "chaque moitié retrouve sa taille")
	sim.kill(sim.players[1], 1, 0, true)
	_run(sim, 1)
	_check(sim.players.size() == 2, "le clone meurt avec l'original")
	sim = _duel(Abilities.DUPLICATOR)
	var before := sim.platforms.size()
	_use(sim, 1, PI / 2, 5)
	_run(sim, 60)
	_check(sim.platforms.size() == before + 1 and _apart(sim) and is_equal_approx(sim.platforms[0].scale, 1.0), "une plateforme se divise sans se chevaucher")
	var g := sim._add_entity(Sim.Kind.GRENADE, 1, Vector2(900, 200), 11.0)
	sim._split_entity(g)
	_check(_count(sim, Sim.Kind.GRENADE) == 2, "une grenade se divise en deux")
	# L'original charge son rayon : le clone est cloué avec lui.
	sim = _duel(Abilities.BEAM)
	sim._split_player(sim.players[0])
	_run(sim, 60)
	var clone := sim.players[-1]
	_run(sim, 5, {1: {"move": Vector2.LEFT, "aim": -PI / 2, "buttons": FIRE}})
	var at := clone.pos
	_run(sim, 40, {1: {"move": Vector2.LEFT, "aim": -PI / 2, "buttons": FIRE}})
	var stuck := clone.pos.distance_to(at) < 3.0
	_run(sim, 30, {1: {"move": Vector2.LEFT, "aim": -PI / 2, "buttons": 0}})
	_check(stuck and clone.pos.distance_to(at) > 60.0, "le clone ne bouge que si l'original le peut")


func _test_every_ability_runs() -> void:
	for a in range(1, Abilities.LIST.size()):
		var sim := _duel(a)
		var used := false
		for i in 25:
			sim.step({1: {"move": Vector2.ZERO, "aim": -0.6, "buttons": FIRE}})
			used = used or sim.players[0].cooldowns[0] > 0.0 or not sim.entities.is_empty()
		_check(used, "utilisation : " + str(Abilities.LIST[a]["name"]))
		_run(sim, 400)


# --- Règles du terrain, des tailles et des équipes ---------------------------

## Vrai si aucune paire de plateformes ne se chevauche (à un demi-pixel près).
func _apart(sim: Sim) -> bool:
	for i in sim.platforms.size():
		for j in range(i + 1, sim.platforms.size()):
			var a := sim.platforms[i]
			var b := sim.platforms[j]
			if a.solid() and b.solid():
				var hit := sim._overlap(a, b)
				if not hit.is_empty() and hit[1] > 0.5:
					return false
	return true


## Arène vide : seulement les plateformes demandées, chacune [centre, demi-longueur, rayon].
func _field(list: Array) -> Sim:
	var sim := _duel(Abilities.PUSH)
	sim.platforms.clear()
	for p in sim.players:
		p.plat = null
	for d: Array in list:
		sim._add_platform(d[0], d[1], d[2])
	return sim


func _test_platforms_collide() -> void:
	var still := true
	for m in Maps.LIST.size():
		var sim := Sim.new()
		sim.setup(m, [{"id": 1, "abilities": [1, 2, 3]}])
		sim.players[0].alive = false
		var homes := sim.platforms.map(func(pl: Sim.Platform) -> Vector2: return pl.home)
		_run(sim, 60 * 40)
		for i in homes.size():
			still = still and sim.platforms[i].home == homes[i]
	_check(still, "au repos, aucune arène ne se cogne toute seule")
	var sim := _field([[Vector2(900, 500), 150, 40], [Vector2(960, 520), 80, 30], [Vector2(900, 460), 0, 60]])
	_run(sim, 90)
	_check(_apart(sim), "des plateformes superposées se repoussent")
	for tilt: float in [0.0, 0.6]:
		sim = _field([[Vector2(600, 500), 150, 20], [Vector2(1000, 500), 60, 20]])
		sim.platforms[1].tall = 60.0
		sim.platforms[1].home_angle = tilt
		var clean := true
		for i in 240:
			sim.platforms[0].shift_home(Vector2(2, 0))
			_run(sim, 1)
			clean = clean and _apart(sim)
		_check(clean and (tilt != 0.0 or sim.platforms[1].home.x > 1060.0), "une plateforme en pousse une autre sans y entrer (inclinaison %.1f)" % tilt)


func _test_squash() -> void:
	var sim := _field([[Vector2(900, 700), 150, 30], [Vector2(900, 400), 150, 30]])
	var p := sim.players[0]
	sim.players[1].pos = Vector2(100, 100)
	_place(sim, p, Vector2(900, 650))
	sim.platforms[1].blame(2)
	for i in 200:
		if p.alive:
			sim.players[1].pos = Vector2(100, 100)
			sim.platforms[1].shift_home(Vector2(0, 2.5))
			sim.platforms[1].blame(2)
			_run(sim, 1)
	_check(not p.alive and sim.kills.get(2, 0) == 1, "pris entre deux plateformes, on meurt écrasé")
	sim = _field([[Vector2(700, 700), 200, 30], [Vector2(1010, 640), 60, 30]])
	p = sim.players[0]
	sim.players[1].pos = Vector2(100, -300)
	_place(sim, p, Vector2(700, 650))
	var climbed := false
	for i in 200:
		sim.players[1].pos = Vector2(100, -300)
		sim.step({1: {"move": Vector2.RIGHT, "aim": 0.0, "buttons": 0}})
		climbed = climbed or p.plat == sim.platforms[1]
	_check(p.alive and climbed, "en marchant contre une plateforme, on passe dessus")


func _test_eat() -> void:
	for scale: float in [2.0, 1.8]:
		var sim := _duel(1)
		var big := sim.players[0]
		big.scale = scale
		big.target_scale = scale
		_place(sim, big, Vector2(860, 690))
		_place(sim, sim.players[1], Vector2(860 + 24 + 24 * scale + 12, 700))
		_run(sim, 1)
		var eaten: bool = sim.events.any(func(e: Array) -> bool: return e[0] == "kill" and e[2][2] == Sim.EATEN)
		_check(eaten == (scale == 2.0), "%s fois plus gros : %s" % [scale, "il mange l'autre" if scale == 2.0 else "il ne mange pas"])
	# Au sol, le centre d'un géant est loin au-dessus : c'est le bord dessiné qui compte.
	for gap: float in [4.0, 70.0]:
		var sim := _duel(1)
		var big := sim.players[0]
		big.scale = 6.0
		big.target_scale = 6.0
		big.plat = null
		sim.players[1].plat = null
		big.pos = Vector2(900, 100)
		big.normal = Vector2.UP
		sim.players[1].pos = Vector2(900 + (24 + 144) * 1.1 + gap, 100 + 144 - 24)
		sim.platforms.clear()
		sim.step({})
		_check(sim.players[1].alive == (gap > 50.0), "collé au flanc d'un géant : %s" % ("trop loin, épargné" if gap > 50.0 else "mangé"))


func _test_growth_is_uncapped() -> void:
	var sim := _duel(Abilities.GROWTH)
	var target := sim.players[1]
	for i in 8:
		target.pos = Vector2(100, 100)
		sim._fire_ray(sim.players[0], Abilities.GROWTH, sim.players[0].pos.direction_to(target.pos))
	_check(target.target_scale > 15.0, "agrandir n'a plus de plafond (x%.0f)" % target.target_scale)
	_run(sim, 90)
	var d := Snapshot.decode(Snapshot.encode(sim, Snapshot.EVERYTHING))
	_check(absf(d["players"][1]["scale"] - target.scale) < 0.05, "les grandes tailles passent sur le réseau")


func _test_leaving_the_map() -> void:
	var sim := _duel(1)
	var p := sim.players[0]
	p.plat = null
	p.pos = Vector2(-300, 100)
	_run(sim, 1)
	var alive := p.alive
	p.pos = Vector2(-Sim.OUT_SIDE - 20, 100)
	_run(sim, 1)
	_check(alive and not p.alive, "on peut sortir de l'écran, mais pas trop loin")
	sim = _duel(Abilities.PUSH)
	var pl := sim.players[0].plat
	var count := sim.platforms.size()
	var seen_out := false
	for i in 900:
		pl.shift_home(Vector2(6, 0))
		_run(sim, 1)
		seen_out = seen_out or (pl.pos.x > Sim.WORLD.x + 200.0 and not pl.dead)
	_check(seen_out and pl.dead and sim.platforms.size() == count - 1, "une plateforme sort de l'écran puis disparaît")


func _test_teams() -> void:
	for hurt: bool in [false, true]:
		var sim := Sim.new()
		sim.friendly_fire = hurt
		var roster := []
		for i in 4:
			roster.append({"id": i + 1, "abilities": [Abilities.DASH, Abilities.BOW, Abilities.GUST], "team": i / 2})
		sim.setup(0, roster)
		sim.time = Sim.START_DELAY
		for i in 4:
			sim.players[i].shield_t = 0.0
			_place(sim, sim.players[i], Vector2(760 + i * 110, 700))
		_run(sim, 5)
		_use(sim, 1)
		_run(sim, 4)
		_check(sim.players[1].alive != hurt, "dégâts entre alliés %s" % ("activés" if hurt else "coupés"))
		if not hurt:
			_run(sim, 12)
			_check(not sim.players[2].alive or not sim.players[3].alive, "le dash traverse l'allié et tue l'ennemi")
			sim._explode(sim.players[1].pos, 100.0, 1, Abilities.GRENADE)
			_check(sim.players[1].alive, "l'explosion d'un allié épargne")
			sim.kill(sim.players[2], 1, 0, true)
			sim.kill(sim.players[3], 1, 0, true)
			_check(sim.sides_left() == 1 and sim.alive_players().size() == 2, "la manche se joue à la dernière équipe")
			_check(sim.nearest_enemy(Vector2.ZERO, 1) == null, "un allié n'est jamais une cible")


func _test_same_power_twice() -> void:
	var sim := _duel(Abilities.DASH)
	var p := sim.players[0]
	p.abilities = [Abilities.DASH, Abilities.DASH, Abilities.GRAPPLE]
	_use(sim, 1, PI, 1)
	_run(sim, 20)
	var first := p.cooldowns[0]
	_use(sim, 1, PI, 1, Vector2.ZERO, FIRE * 2)
	_check(first > 3.0 and p.cooldowns[1] > 3.5, "deux dashs se rechargent séparément")
	sim = _duel(Abilities.GRAPPLE)
	p = sim.players[0]
	p.abilities = [Abilities.GRAPPLE, Abilities.DASH, Abilities.GRAPPLE]
	_run(sim, 60, {1: {"move": Vector2.ZERO, "aim": -PI / 2, "buttons": FIRE * 4}})
	_run(sim, 60)
	_check(p.cooldowns[0] == 0.0 and p.cooldowns[2] > 0.0, "le second grappin utilise son propre emplacement")


# --- Bots --------------------------------------------------------------------

## Manches complètes à 12 bots : elles doivent se terminer et rester légères.
# --- Ce que chaque joueur reçoit ---------------------------------------------

## Vrai si l'envoi destiné à viewer reste identique, à l'octet près, quand on change tout
## ce qu'il ne doit pas savoir du joueur p.
func _blind_to(sim: Sim, viewer: int, p: Sim.Player, moves: bool) -> bool:
	var before := Snapshot.encode(sim, viewer)
	var kept := [p.pos, p.aim, p.normal, p.abilities.duplicate(), p.cooldowns.duplicate(), p.act_slot]
	p.abilities[0] = Abilities.DRILL
	p.abilities[2] = Abilities.TELEPORT
	p.cooldowns[0] = 1.3
	p.cooldowns[1] = INF
	p.act_slot = 2
	if moves:
		p.pos += Vector2(7, -5)
		p.aim += 1.0
		p.normal = p.normal.rotated(0.4)
	var after := Snapshot.encode(sim, viewer)
	p.pos = kept[0]
	p.aim = kept[1]
	p.normal = kept[2]
	p.abilities.assign(kept[3])
	p.cooldowns.assign(kept[4])
	p.act_slot = kept[5]
	return before == after


func _hears(sim: Sim, viewer: int, what: String) -> bool:
	return Snapshot.events_for(sim, viewer, Snapshot.prepare(sim)).any(func(e: Array) -> bool: return e[0] == what)


func _test_nothing_leaks() -> void:
	var sim := _duel(Abilities.DASH, Abilities.BOW)
	var foe := sim.players[1]
	_check(_blind_to(sim, 1, foe, false) and not _blind_to(sim, 1, foe, true), "adversaire visible : on reçoit sa position, pas ses pouvoirs")
	_check(not _blind_to(sim, 2, foe, false), "chacun reçoit ses propres pouvoirs et recharges")

	foe.invisible_t = 3.0
	_check(_blind_to(sim, 1, foe, true) and not _blind_to(sim, 2, foe, true), "adversaire invisible : sa position n'est pas envoyée")
	sim.events.clear()
	foe.buttons = 0
	sim.step({2: {"move": Vector2.ZERO, "aim": 0.0, "buttons": Sim.BTN_JUMP}})
	_check(_hears(sim, 2, "jump") and not _hears(sim, 1, "jump"), "le saut d'un invisible ne s'entend que chez lui")
	foe.act = Abilities.BEAM
	foe.phase = 1
	foe.point = Vector2(300, 300)
	var d := Snapshot.decode(Snapshot.encode(sim, 1))
	_check(_blind_to(sim, 1, foe, true) and d["players"][1]["point"] == Vector2(300, 300), "rayon d'un invisible : on voit où il frappe, pas d'où il part")
	foe.act = Abilities.DRILL
	_check(not _blind_to(sim, 1, foe, true), "un invisible qui creuse se voit à sa poussière")

	foe.act = -1
	foe.phase = 0
	foe.invisible_t = 0.0
	foe.gone_t = 1.0
	_check(_blind_to(sim, 1, foe, true), "adversaire éclipsé : sa position n'est pas envoyée")
	foe.gone_t = 0.0
	foe.alive = false
	_check(_blind_to(sim, 1, foe, true), "adversaire mort : sa position n'est pas envoyée")

	sim = _duel(1)
	foe = sim.players[1]
	foe.pos = Vector2(1000, 300)
	foe.plat = null
	sim._add_entity(Sim.Kind.CLOUD, 1, Vector2(1000, 300), 80.0).age = 1.0
	_check(_blind_to(sim, 1, foe, true), "adversaire dans la fumée : sa position n'est pas envoyée")
	var bomb := sim._add_entity(Sim.Kind.GRENADE, 2, Vector2(1000, 300), 9.0)
	_check(Snapshot.decode(Snapshot.encode(sim, 1))["entities"].size() == 1, "ni la grenade qu'il tient")
	bomb.dead = true
	foe.pos.x += 70.0
	_check(not _blind_to(sim, 1, foe, true), "il redevient visible dès qu'il dépasse")

	# Une vraie partie de bots : chaque envoi doit se relire, sans rien sur les joueurs cachés.
	var roster := []
	for i in 8:
		roster.append({"id": i + 1, "abilities": [Abilities.INVISIBLE, Abilities.SMOKE, Abilities.DUPLICATOR]})
	sim = Sim.new()
	sim.setup(1, roster)
	var bots := []
	for i in 8:
		bots.append(Bot.new())
	var hidden := 0
	var clean := true
	for t in 900:
		var inputs := {}
		for i in 8:
			inputs[i + 1] = bots[i].think(sim, sim.players[i])
		sim.step(inputs)
		sim.events.clear()
		if t % 6:
			continue
		var common := Snapshot.prepare(sim)
		for viewer in [1, 5]:
			d = Snapshot.decode(Snapshot.encode(sim, viewer, common))
			clean = clean and d["entities"].size() <= sim.entities.size() and d["platforms"].size() == sim.platforms.size()
			for p: Dictionary in d["players"]:
				var real := sim.players.filter(func(o: Sim.Player) -> bool: return o.id == p["id"])
				clean = clean and real.size() == 1 and (p["abilities"].is_empty() or p["id"] == viewer)
				if Snapshot.hides(real[0], viewer, common):
					hidden += 1
					clean = clean and p["pos"] == Vector2.ZERO and p["aim"] == 0.0
				else:
					clean = clean and (p["pos"] as Vector2).distance_to(real[0].pos) < 0.2
	_check(clean and hidden > 50, "partie de bots : aucun envoi ne trahit un joueur caché (%d cas)" % hidden)


func _test_bot_matches() -> void:
	var worst_bytes := 0
	var ticks := 0
	var longest := 0.0
	var finished := 0
	var total := Maps.LIST.size() * 2
	var used := {}
	var started := Time.get_ticks_usec()
	for m in total:
		var sim := Sim.new()
		var bots := {}
		var roster := []
		for i in 12:
			roster.append({"id": i + 1, "abilities": Abilities.random_set()})
			bots[i + 1] = Bot.new()
		sim.setup(m % Maps.LIST.size(), roster, m % Sim.MODS.size())
		var steps := 0
		while sim.alive_players().size() > 1 and steps < 60 * 150:
			var inputs := {}
			for p in sim.alive_players():
				inputs[p.id] = bots[p.id].think(sim, p)
			sim.step(inputs)
			for e: Array in sim.events:
				if e[0] == "kill":
					used[e[2][2]] = used.get(e[2][2], 0) + 1
			sim.events.clear()
			worst_bytes = maxi(worst_bytes, Snapshot.encode(sim, Snapshot.EVERYTHING).size())
			ticks += 1
			steps += 1
		longest = maxf(longest, steps / 60.0)
		if sim.alive_players().size() <= 1:
			finished += 1
	var ms := (Time.get_ticks_usec() - started) / 1000.0 / ticks
	_check(finished == total, "%d manches de bots terminées (la plus longue : %.0f s)" % [total, longest])
	_check(ms < 8.0, "%.2f ms par tick à 12 joueurs (budget 16,6)" % ms)
	_check(worst_bytes < 2600, "plus gros instantané : %d octets" % worst_bytes)
	var causes := []
	for c: int in used:
		causes.append("%s %d" % [Abilities.LIST[c]["name"] if c >= 0 else {-1: "Eau", -2: "Écrasé", -3: "Mangé", -4: "Hors carte"}[c], used[c]])
	print("       causes : " + ", ".join(causes))
