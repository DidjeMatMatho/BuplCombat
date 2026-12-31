extends Node
## Autoload "Net" : connexion, liste des joueurs et déroulement du match.
## L'hôte fait autorité : les clients envoient leurs touches et reçoivent l'état.

signal players_changed
signal phase_changed
signal snapshot_received(bytes: PackedByteArray)
signal events_received(events: Array)
signal session_ended(reason: String)

const Abilities = preload("res://game/abilities.gd")
const Bot = preload("res://game/bot.gd")
const Discovery = preload("res://net/lan_discovery.gd")
const Hats = preload("res://ui/hats.gd")
const Maps = preload("res://game/maps.gd")
const Sim = preload("res://game/sim.gd")
const Snapshot = preload("res://game/snapshot.gd")

const PORT := 42420
const VERSION := 4              ## À augmenter dès que le protocole ou les règles changent.
const MAX_PLAYERS := 12
const INTERMISSION := 10.0
const END_DELAY := 2.2          ## Laisse voir la dernière mort (et les égalités).

const BOT_NAMES: Array[String] = [
	"Gluon", "Splotch", "Bavouille", "Gloubi", "Flaquinou", "Mollo", "Viscosine", "Ploc",
	"Gélatine", "Blobert", "Slurpy", "Patouille", "Gommette",
]

const COLORS: Array[Color] = [
	Color("d2453b"), Color("3565b5"), Color("36967c"), Color("ecb935"),
	Color("8661a8"), Color("e57d36"), Color("83c5d6"), Color("eda0b4"),
	Color("93ad3e"), Color("f2ede0"), Color("94613f"), Color("565a66"),
]

## Équipes : nom, puis couleur commune déclinée pour chaque membre.
const TEAMS: Array[Dictionary] = [
	{"name": "Les Rouges", "color": Color("d2453b")}, {"name": "Les Bleus", "color": Color("3f74c4")},
	{"name": "Les Verts", "color": Color("5f9e3f")}, {"name": "Les Jaunes", "color": Color("ecb935")},
]

enum Phase { NONE, LOBBY, PLAYING, INTERMISSION }

var discovery: Discovery
var players := {}               ## id -> {"name", "color", "hat", "abilities", "score", "kills", "deaths", "bot", "team"}
var phase := Phase.NONE
var phase_info := {}            ## "round", "mod", "winner", "champion", "team", "target", "ends_in"
var my_name := "Joueur"
var my_abilities: Array[int] = Abilities.DEFAULT.duplicate()
var my_hat := 0
var my_color := -1              ## Couleur souhaitée, -1 : la première libre.
var target_score := 5
var chaos := 1                  ## Manches spéciales : 0 jamais, 1 parfois, 2 toujours.
var bot_level := 1
var team_count := 0             ## 0 : chacun pour soi, sinon 2 à 4 équipes.
var friendly_fire := false      ## Dégâts entre coéquipiers.

# Réservé à l'hôte
var _sim: Sim = null
var _inputs := {}
var _bots := {}
var _next_bot := -1
var _round := 0
var _timer := 0.0
var _last_map := -1
var _last_mod := 0
var _team_scores: Array[int] = [0, 0, 0, 0]
var _slow := 0                  ## Ralenti sur la dernière mort.


func _ready() -> void:
	discovery = Discovery.new()
	add_child(discovery)
	# Les clients ne parlent qu'à l'hôte : inutile de leur annoncer les autres.
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func() -> void:
		_register.rpc_id(1, VERSION, my_name, my_abilities, [my_hat, my_color]))
	multiplayer.connection_failed.connect(leave.bind("Connexion impossible. Vérifie l'adresse et le pare-feu de l'hôte."))
	multiplayer.server_disconnected.connect(leave.bind("L'hôte a fermé la partie."))


func is_host() -> bool:
	return phase != Phase.NONE and multiplayer.is_server()


func my_id() -> int:
	return multiplayer.get_unique_id() if multiplayer.multiplayer_peer else 0


# --- Connexion ---------------------------------------------------------------

func host() -> String:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_server(PORT, MAX_PLAYERS) != OK:
		return "Impossible d'héberger : le port %d est déjà utilisé." % PORT
	multiplayer.multiplayer_peer = peer
	discovery.start_host(func() -> Dictionary: return {
		"name": players[1]["name"], "players": players.size(),
		"max": MAX_PLAYERS, "version": VERSION,
	})
	_add_player(1, my_name, my_abilities, false, [my_hat, my_color])
	_set_phase(Phase.LOBBY, {})
	return ""


func join(address: String) -> String:
	var peer := ENetMultiplayerPeer.new()
	if peer.create_client(address, PORT) != OK:
		return "Adresse invalide."
	multiplayer.multiplayer_peer = peer
	return ""


func leave(reason := "") -> void:
	discovery.stop()
	if multiplayer.multiplayer_peer:
		multiplayer.multiplayer_peer.close()
	multiplayer.multiplayer_peer = OfflineMultiplayerPeer.new()
	players.clear()
	_inputs.clear()
	_bots.clear()
	_sim = null
	phase = Phase.NONE
	phase_info = {}
	team_count = 0
	friendly_fire = false
	session_ended.emit(reason)


@rpc("any_peer", "call_remote", "reliable")
func _register(version: int, player_name: String, abilities: Array, look: Array = []) -> void:
	if not multiplayer.is_server():
		return
	var id := multiplayer.get_remote_sender_id()
	if players.has(id):
		return
	var refusal := ""
	if version != VERSION:
		refusal = "Version du jeu différente de celle de l'hôte."
	elif players.size() >= MAX_PLAYERS:
		refusal = "La partie est pleine."
	if refusal:
		_refused.rpc_id(id, refusal)
		return
	_add_player(id, player_name, abilities, false, look)
	_sync_phase.rpc_id(id, phase, phase_info)


@rpc("authority", "call_remote", "reliable")
func _refused(reason: String) -> void:
	# Différé : on ne ferme pas la connexion pendant qu'elle livre ce message.
	leave.call_deferred(reason)


func _on_peer_disconnected(id: int) -> void:
	if is_host() and players.has(id):
		_remove_player(id)


# --- Joueurs -----------------------------------------------------------------

func _add_player(id: int, player_name: String, abilities: Array, bot: bool, look: Array) -> void:
	var color := _free_color(id, look[1] if look.size() == 2 and look[1] is int else -1)
	var clean := player_name.strip_edges().strip_escapes().left(14)
	players[id] = {
		"name": clean if clean else "Joueur", "color": color,
		"hat": _valid_hat(look[0] if look.size() == 2 else 0), "kills": 0, "deaths": 0,
		"abilities": Abilities.sanitize(abilities), "score": _team_scores[_smallest_team()] if team_count else 0, "bot": bot, "team": _smallest_team(),
	}
	_broadcast_players()


func _remove_player(id: int) -> void:
	players.erase(id)
	_inputs.erase(id)
	_bots.erase(id)
	if _sim:
		_sim.remove_player(id)
	# Différé : si plusieurs joueurs partent ensemble, ENet doit d'abord tous
	# les retirer, sinon on enverrait la liste à des connexions déjà fermées.
	_broadcast_players.call_deferred()


func add_bot() -> void:
	if is_host() and players.size() < MAX_PLAYERS:
		_bots[_next_bot] = Bot.new()
		_add_player(_next_bot, BOT_NAMES[-_next_bot % BOT_NAMES.size()], Abilities.random_set(), true, [randi_range(0, Hats.LIST.size() - 1), -1])
		_next_bot -= 1


func remove_bot() -> void:
	if is_host() and not _bots.is_empty():
		_remove_player(_bots.keys().back())


func choose_abilities(ids: Array[int]) -> void:
	my_abilities = Abilities.sanitize(ids)
	if phase == Phase.NONE:
		return
	if is_host():
		_store_abilities(1, my_abilities)
	else:
		_send_abilities.rpc_id(1, my_abilities)


@rpc("any_peer", "call_remote", "reliable")
func _send_abilities(ids: Array) -> void:
	if multiplayer.is_server():
		_store_abilities(multiplayer.get_remote_sender_id(), ids)


func _store_abilities(id: int, ids: Array) -> void:
	if players.has(id):
		players[id]["abilities"] = Abilities.sanitize(ids)
		_broadcast_players()


## Joueurs distants inscrits. Une connexion qui ne s'est pas présentée ne reçoit rien.
func _remotes() -> Array[int]:
	var out: Array[int] = []
	for id in multiplayer.get_peers():
		if players.has(id):
			out.append(id)
	return out


func _broadcast_players() -> void:
	# Les pouvoirs choisis par les autres restent chez l'hôte.
	var shared := {}
	for id: int in players:
		shared[id] = players[id].duplicate()
		shared[id].erase("abilities")
	for id in _remotes():
		_sync_players.rpc_id(id, shared, team_count, friendly_fire)
	players_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_players(data: Dictionary, team_total: int, hurt_allies: bool) -> void:
	players = data
	team_count = team_total
	friendly_fire = hurt_allies
	players_changed.emit()


# --- Déroulement du match (hôte) ---------------------------------------------

func start_match() -> void:
	if not is_host() or phase != Phase.LOBBY:
		return
	for p: Dictionary in players.values():
		p["score"] = 0
		p["kills"] = 0
		p["deaths"] = 0
	_team_scores.fill(0)
	_round = 0
	_broadcast_players()
	_start_round()


func skip_intermission() -> void:
	if is_host() and phase == Phase.INTERMISSION:
		_timer = 0.0


func _start_round() -> void:
	_round += 1
	var choices := range(Maps.LIST.size())
	choices.erase(_last_map)
	_last_map = choices.pick_random()
	for id: int in _bots:
		players[id]["abilities"] = Abilities.random_set()
	var roster := []
	for id: int in players:
		roster.append({"id": id, "abilities": players[id]["abilities"], "team": team_of(id)})
	_inputs.clear()
	_sim = Sim.new()
	var mod := 0
	if chaos == 2 or (chaos == 1 and _round > 1 and randf() < 0.35):
		var mods := range(1, Sim.MODS.size())
		mods.erase(_last_mod)
		mod = mods.pick_random()
		_last_mod = mod
	_sim.friendly_fire = friendly_fire
	_sim.setup(_last_map, roster, mod)
	_slow = 0
	_timer = END_DELAY
	_set_phase(Phase.PLAYING, {"round": _round, "target": target_score, "map": _last_map, "mod": mod})


func _physics_process(delta: float) -> void:
	if not is_host():
		return
	match phase:
		Phase.PLAYING:
			_tick_round(delta)
		Phase.INTERMISSION:
			_timer -= delta
			if _timer <= 0.0:
				if phase_info["champion"] != 0:
					_set_phase(Phase.LOBBY, {"champion": phase_info["champion"], "team": phase_info["team"]})
				else:
					_start_round()


func _tick_round(delta: float) -> void:
	# Une image sur trois une fois la manche jouée : ralenti sur la dernière mort.
	var survivors_needed := 1 if sides_at_start() > 1 else 0
	var over := _sim.sides_left() <= survivors_needed
	if over:
		_timer -= delta
		if _timer <= 0.0:
			_end_round()
			return
		_slow += 1
		if _slow < 60 and _slow % 3 != 0:
			return
	for id: int in _bots:
		_bots[id].level = bot_level
		var p := _sim.get_player(id)
		if p and p.alive:
			_inputs[id] = _bots[id].think(_sim, p)
	_sim.step(_inputs)
	# Un envoi par joueur : chacun ne reçoit que ce que son écran doit montrer.
	var common := Snapshot.prepare(_sim)
	for id in _remotes():
		_sync_snapshot.rpc_id(id, Snapshot.encode(_sim, id, common))
		var heard := Snapshot.events_for(_sim, id, common)
		if not heard.is_empty():
			_sync_events.rpc_id(id, heard)
	# L'hôte affiche la même chose qu'un joueur ordinaire.
	snapshot_received.emit(Snapshot.encode(_sim, 1, common))
	if not _sim.events.is_empty():
		events_received.emit(Snapshot.events_for(_sim, 1, common))
		_sim.events = []


func _end_round() -> void:
	var winner := 0
	var champion := 0
	var alive := _sim.alive_players()
	for p in _sim.players:
		if players.has(p.id):
			players[p.id]["kills"] += _sim.kills.get(p.id, 0)
			players[p.id]["deaths"] += 0 if p.alive else 1
	var team := -1
	if sides_at_start() > 1 and _sim.sides_left() == 1 and players.has(alive[0].id):
		winner = alive[0].id
		team = alive[0].team
		if team >= 0:
			_team_scores[team] += 1
			_share_scores()
		else:
			players[winner]["score"] += 1
		if players[winner]["score"] >= target_score:
			champion = winner
	_sim = null
	_timer = INTERMISSION
	_broadcast_players()
	_set_phase(Phase.INTERMISSION, {
		"round": _round, "target": target_score, "winner": winner,
		"champion": champion, "team": team, "ends_in": INTERMISSION,
	})


func _set_phase(new_phase: Phase, info: Dictionary) -> void:
	for id in _remotes():
		_sync_phase.rpc_id(id, new_phase, info)
	phase = new_phase
	phase_info = info
	phase_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_phase(new_phase: int, info: Dictionary) -> void:
	phase = new_phase as Phase
	phase_info = info
	phase_changed.emit()


# --- Flux temps réel ---------------------------------------------------------

## reach : distance entre le joueur et le curseur.
func send_input(move: Vector2, aim: float, reach: float, buttons: int) -> void:
	if is_host():
		_inputs[1] = {"move": move, "aim": aim, "reach": reach, "buttons": buttons}
	else:
		_receive_input.rpc_id(1, move, aim, reach, buttons)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_input(move: Vector2, aim: float, reach: float, buttons: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if multiplayer.is_server() and players.has(id) and move.is_finite() and is_finite(aim) and is_finite(reach):
		_inputs[id] = {"move": move, "aim": aim, "reach": clampf(reach, 0.0, 4000.0), "buttons": buttons}


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _sync_snapshot(bytes: PackedByteArray) -> void:
	snapshot_received.emit(bytes)


@rpc("authority", "call_remote", "reliable")
func _sync_events(events: Array) -> void:
	events_received.emit(events)


## Seul dans la partie (ou tous dans la même équipe), on joue jusqu'à la dernière mort.
func sides_at_start() -> int:
	if not _sim:
		return 0
	var seen := {}
	for p in _sim.players:
		if not p.is_clone():
			seen[Vector2i(0, p.team) if p.team >= 0 else Vector2i(1, p.id)] = true
	return seen.size()


# --- Équipes -----------------------------------------------------------------

## Équipe du joueur, ou -1 quand chacun joue pour soi.
func team_of(id: int) -> int:
	return players[id].get("team", 0) if team_count and players.has(id) else -1


## Couleur affichée : la sienne, ou une nuance de celle de son équipe.
func color_of(id: int) -> Color:
	if not players.has(id):
		return Color.GRAY
	var team := team_of(id)
	if team < 0:
		return COLORS[players[id]["color"]]
	var rank := 0
	for other: int in players:
		if other == id:
			break
		rank += 1 if players[other]["team"] == team else 0
	var base: Color = TEAMS[team]["color"]
	return [base, base.lightened(0.28), base.darkened(0.22), base.lightened(0.48), base.darkened(0.38), base.lightened(0.14)][rank % 6]


## Vrai si la victoire annoncée par phase_info (clé "winner" ou "champion") est la sienne.
func shares_win(id: int, key: String) -> bool:
	var who: int = phase_info.get(key, 0)
	if who == 0 or not players.has(id):
		return false
	var team: int = phase_info.get("team", -1)
	return id == who or (team >= 0 and team_of(id) == team)


func _smallest_team() -> int:
	var sizes: Array[int] = []
	for t in maxi(1, team_count):
		sizes.append(players.values().filter(func(p: Dictionary) -> bool: return p.get("team", 0) == t).size())
	return sizes.find(sizes.min())


## Change le mode (hôte) et répartit tout le monde, humains d'abord.
func set_team_count(count: int) -> void:
	if not is_host() or phase != Phase.LOBBY:
		return
	team_count = count
	_team_scores.fill(0)
	var ids := players.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return not players[a]["bot"] and players[b]["bot"])
	for i in ids.size():
		players[ids[i]]["team"] = i % maxi(1, count)
	_broadcast_players()


func set_friendly_fire(on: bool) -> void:
	if is_host():
		friendly_fire = on
		_broadcast_players()


## Passe un joueur dans l'équipe suivante. Chacun peut se déplacer, l'hôte déplace tout le monde.
func next_team(id: int) -> void:
	if is_host():
		_store_team(id)
	elif id == my_id():
		_send_next_team.rpc_id(1)


@rpc("any_peer", "call_remote", "reliable")
func _send_next_team() -> void:
	if multiplayer.is_server():
		_store_team(multiplayer.get_remote_sender_id())


func _store_team(id: int) -> void:
	if team_count and phase != Phase.PLAYING and players.has(id):
		players[id]["team"] = (players[id]["team"] + 1) % team_count
		_share_scores()
		_broadcast_players()


## En équipes, chacun affiche le score de son équipe.
func _share_scores() -> void:
	for p: Dictionary in players.values():
		p["score"] = _team_scores[p["team"]]


# --- Apparence ---------------------------------------------------------------

func choose_look(hat: int, color: int) -> void:
	my_hat = hat
	my_color = color
	if phase == Phase.NONE:
		return
	if is_host():
		_store_look(1, hat, color)
	else:
		_send_look.rpc_id(1, hat, color)


@rpc("any_peer", "call_remote", "reliable")
func _send_look(hat: int, color: int) -> void:
	if multiplayer.is_server():
		_store_look(multiplayer.get_remote_sender_id(), hat, color)


func _store_look(id: int, hat: int, color: int) -> void:
	if players.has(id):
		players[id]["hat"] = _valid_hat(hat)
		players[id]["color"] = _free_color(id, color)
		_broadcast_players()


func _valid_hat(hat: Variant) -> int:
	return clampi(hat, 0, Hats.LIST.size() - 1) if hat is int else 0


## La couleur voulue si elle est libre, sinon la sienne, sinon la première libre.
func _free_color(id: int, wanted: int) -> int:
	var used := []
	for other: int in players:
		if other != id:
			used.append(players[other]["color"])
	if wanted >= 0 and wanted < COLORS.size() and not used.has(wanted):
		return wanted
	if players.has(id):
		return players[id]["color"]
	var color := 0
	while used.has(color):
		color += 1
	return color


## Latence vers l'hôte en millisecondes, -1 si sans objet.
func ping() -> int:
	var peer := multiplayer.multiplayer_peer as ENetMultiplayerPeer
	if peer == null or is_host() or peer.get_connection_status() != MultiplayerPeer.CONNECTION_CONNECTED:
		return -1
	return int(peer.get_peer(1).get_statistic(ENetPacketPeer.PEER_ROUND_TRIP_TIME))
