extends SceneTree
## Test réseau réel, un processus par joueur (voir tests/run_lan_test.ps1).
##   hôte   : -- --role=host --clients=7
##   client : -- --role=client --name=C1

const Snapshot = preload("res://game/snapshot.gd")

var _net: Node
var _args := {}
var _t := 0.0
var _snapshots := 0
var _events := 0
var _moved := 0.0
var _leaks := 0
var _last_pos := Vector2.INF
var _joining := false
var _phases: Array[int] = []


func _initialize() -> void:
	for a in OS.get_cmdline_user_args():
		_args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	_start.call_deferred()


func _start() -> void:
	_net = root.get_node("Net")
	_net.phase_changed.connect(_on_phase)
	_net.snapshot_received.connect(_on_snapshot)
	_net.events_received.connect(func(e: Array) -> void: _events += e.size())
	_net.session_ended.connect(func(reason: String) -> void:
		if reason:
			_finish(false, "session terminée : " + reason))
	if _args["--role"] == "host":
		_net.my_name = "Hote"
		_net.target_score = 1
		var problem: String = _net.host()
		if problem:
			_finish(false, problem)
	else:
		_net.my_name = _args["--name"]
		_net.discovery.start_search()


func _physics_process(delta: float) -> bool:
	if not _net:
		return false
	_t += delta
	if _t > 110.0:
		_finish(false, "délai dépassé")
	var lobby: int = _net.Phase.LOBBY
	if _args["--role"] == "host":
		if _net.phase == lobby and _phases.size() == 1 and _net.players.size() == int(_args["--clients"]) + 1:
			_net.start_match()
	elif not _joining and not _net.discovery.games.is_empty():
		_joining = true
		var ip: String = _net.discovery.games.keys()[0]
		_net.discovery.stop()
		_net.join(ip)
	if _net.phase == _net.Phase.PLAYING:
		# Va-et-vient avec sauts et tirs, différent pour chaque joueur.
		var s := _t + float(_net.my_id() % 7)
		_net.send_input(Vector2(signf(sin(s * 2.0)), 0), s * 1.7, 300.0, 1 << (int(s * 5.0) % 4))
	return false


func _on_snapshot(bytes: PackedByteArray) -> void:
	_snapshots += 1
	for p: Dictionary in Snapshot.decode(bytes)["players"]:
		if p["id"] != _net.my_id() and not p["abilities"].is_empty():
			_leaks += 1
		if p["id"] == _net.my_id() and p["flags"] & Snapshot.ALIVE:
			if _last_pos != Vector2.INF:
				_moved += _last_pos.distance_to(p["pos"])
			_last_pos = p["pos"]


func _on_phase() -> void:
	_phases.append(_net.phase)
	if _net.phase == _net.Phase.INTERMISSION:
		var known: bool = _args["--role"] != "host" and _net.players.values().any(func(p: Dictionary) -> bool: return p.has("abilities"))
		var ok: bool = _leaks == 0 and not known and _snapshots > 120 and _moved > 50.0 and _net.players.size() == int(_args["--clients"]) + 1
		# L'hôte reste un instant pour que tous reçoivent la fin de manche.
		if _args["--role"] == "host":
			await create_timer(1.5).timeout
		_finish(ok, "%d joueurs, %d instantanés, %d événements, %d px parcourus" % [
				_net.players.size(), _snapshots, _events, _moved])


func _finish(ok: bool, what: String) -> void:
	print("%s %s : %s" % ["ok    " if ok else "ECHEC ", _net.my_name, what])
	quit(0 if ok else 1)
