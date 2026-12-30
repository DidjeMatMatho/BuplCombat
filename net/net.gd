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
const Maps = preload("res://game/maps.gd")
const Sim = preload("res://game/sim.gd")
const Snapshot = preload("res://game/snapshot.gd")

const PORT := 42420
const VERSION := 1              ## À augmenter dès que le protocole ou les règles changent.
const MAX_PLAYERS := 12
const INTERMISSION := 10.0
const END_DELAY := 1.3          ## Laisse voir la dernière mort (et les égalités).

const COLORS: Array[Color] = [
	Color("ef476f"), Color("3a86ff"), Color("06d6a0"), Color("ffd166"),
	Color("9b5de5"), Color("ff8c42"), Color("00bbf9"), Color("f15bb5"),
	Color("8ac926"), Color("f8f9fa"), Color("a47148"), Color("5c677d"),
]

enum Phase { NONE, LOBBY, PLAYING, INTERMISSION }

var discovery: Discovery
var players := {}               ## id -> {"name", "color", "abilities", "score", "bot"}
var phase := Phase.NONE
var phase_info := {}            ## "round", "winner", "champion", "target", "ends_in"
var my_name := "Joueur"
var my_abilities: Array[int] = Abilities.DEFAULT.duplicate()
var target_score := 5

# Réservé à l'hôte
var _sim: Sim = null
var _inputs := {}
var _bots := {}
var _next_bot := -1
var _round := 0
var _timer := 0.0
var _last_map := -1


func _ready() -> void:
	discovery = Discovery.new()
	add_child(discovery)
	# Les clients ne parlent qu'à l'hôte : inutile de leur annoncer les autres.
	(multiplayer as SceneMultiplayer).server_relay = false
	multiplayer.peer_disconnected.connect(_on_peer_disconnected)
	multiplayer.connected_to_server.connect(func() -> void:
		_register.rpc_id(1, VERSION, my_name, my_abilities))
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
	_add_player(1, my_name, my_abilities, false)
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
	session_ended.emit(reason)


@rpc("any_peer", "call_remote", "reliable")
func _register(version: int, player_name: String, abilities: Array) -> void:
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
	_add_player(id, player_name, abilities, false)
	_sync_phase.rpc_id(id, phase, phase_info)


@rpc("authority", "call_remote", "reliable")
func _refused(reason: String) -> void:
	# Différé : on ne ferme pas la connexion pendant qu'elle livre ce message.
	leave.call_deferred(reason)


func _on_peer_disconnected(id: int) -> void:
	if is_host() and players.has(id):
		_remove_player(id)


# --- Joueurs -----------------------------------------------------------------

func _add_player(id: int, player_name: String, abilities: Array, bot: bool) -> void:
	var used := players.values().map(func(p: Dictionary) -> int: return p["color"])
	var color := 0
	while used.has(color):
		color += 1
	var clean := player_name.strip_edges().strip_escapes().left(14)
	players[id] = {
		"name": clean if clean else "Joueur", "color": color,
		"abilities": Abilities.sanitize(abilities), "score": 0, "bot": bot,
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
		_add_player(_next_bot, "Bot %d" % -_next_bot, Abilities.random_set(), true)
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


func _broadcast_players() -> void:
	_sync_players.rpc(players)
	players_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_players(data: Dictionary) -> void:
	players = data
	players_changed.emit()


# --- Déroulement du match (hôte) ---------------------------------------------

func start_match() -> void:
	if not is_host() or phase != Phase.LOBBY:
		return
	for p: Dictionary in players.values():
		p["score"] = 0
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
		roster.append({"id": id, "abilities": players[id]["abilities"]})
	_inputs.clear()
	_sim = Sim.new()
	_sim.setup(_last_map, roster)
	_timer = END_DELAY
	_set_phase(Phase.PLAYING, {"round": _round, "target": target_score})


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
					_set_phase(Phase.LOBBY, {"champion": phase_info["champion"]})
				else:
					_start_round()


func _tick_round(delta: float) -> void:
	for id: int in _bots:
		var p := _sim.get_player(id)
		if p and p.alive:
			_inputs[id] = _bots[id].think(_sim, p)
	_sim.step(_inputs)
	var bytes := Snapshot.encode(_sim)
	_sync_snapshot.rpc(bytes)
	snapshot_received.emit(bytes)
	if not _sim.events.is_empty():
		_sync_events.rpc(_sim.events)
		events_received.emit(_sim.events)
		_sim.events = []

	# Seul dans la partie, on joue jusqu'à sa propre mort (entraînement).
	var survivors_needed := 1 if _sim.players.size() > 1 else 0
	if _sim.alive_players().size() <= survivors_needed:
		_timer -= delta
		if _timer <= 0.0:
			_end_round()


func _end_round() -> void:
	var winner := 0
	var champion := 0
	var alive := _sim.alive_players()
	if _sim.players.size() > 1 and alive.size() == 1 and players.has(alive[0].id):
		winner = alive[0].id
		players[winner]["score"] += 1
		if players[winner]["score"] >= target_score:
			champion = winner
	_sim = null
	_timer = INTERMISSION
	_broadcast_players()
	_set_phase(Phase.INTERMISSION, {
		"round": _round, "target": target_score, "winner": winner,
		"champion": champion, "ends_in": INTERMISSION,
	})


func _set_phase(new_phase: Phase, info: Dictionary) -> void:
	_sync_phase.rpc(new_phase, info)
	phase = new_phase
	phase_info = info
	phase_changed.emit()


@rpc("authority", "call_remote", "reliable")
func _sync_phase(new_phase: int, info: Dictionary) -> void:
	phase = new_phase as Phase
	phase_info = info
	phase_changed.emit()


# --- Flux temps réel ---------------------------------------------------------

func send_input(move: Vector2, aim: float, buttons: int) -> void:
	if is_host():
		_inputs[1] = {"move": move, "aim": aim, "buttons": buttons}
	else:
		_receive_input.rpc_id(1, move, aim, buttons)


@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _receive_input(move: Vector2, aim: float, buttons: int) -> void:
	if multiplayer.is_server() and move.is_finite() and is_finite(aim):
		_inputs[multiplayer.get_remote_sender_id()] = {"move": move, "aim": aim, "buttons": buttons}


@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _sync_snapshot(bytes: PackedByteArray) -> void:
	snapshot_received.emit(bytes)


@rpc("authority", "call_remote", "reliable")
func _sync_events(events: Array) -> void:
	events_received.emit(events)
