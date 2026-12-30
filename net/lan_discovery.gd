extends Node
## Recherche de parties sur le réseau local.
## Le client diffuse une question, l'hôte répond : seul l'hôte a donc besoin
## d'être autorisé dans le pare-feu.

signal games_changed

const PORT := 42421
const QUESTION := "BUPL?"

var games := {}                 ## ip -> {"name", "players", "max", "version", "seen"}

var _socket: PacketPeerUDP = null
var _hosting := false
var _info := Callable()
var _timer := 0.0


## info : fonction renvoyant le dictionnaire décrivant la partie.
func start_host(info: Callable) -> bool:
	stop()
	_socket = PacketPeerUDP.new()
	if _socket.bind(PORT) != OK:
		_socket = null
		return false
	_hosting = true
	_info = info
	return true


func start_search() -> void:
	stop()
	_socket = PacketPeerUDP.new()
	_socket.bind(0)
	_socket.set_broadcast_enabled(true)


func stop() -> void:
	if _socket:
		_socket.close()
	_socket = null
	_hosting = false
	_timer = 0.0
	games.clear()


func _process(delta: float) -> void:
	if not _socket:
		return
	if not _hosting:
		_timer -= delta
		if _timer <= 0.0:
			_timer = 1.0
			_ask()
			_forget_old()
	while _socket.get_available_packet_count() > 0:
		var text := _socket.get_packet().get_string_from_utf8()
		var ip := _socket.get_packet_ip()
		if _hosting:
			if text == QUESTION:
				_socket.set_dest_address(ip, _socket.get_packet_port())
				_socket.put_packet(JSON.stringify(_info.call()).to_utf8_buffer())
		else:
			_read_answer(ip, text)


func _ask() -> void:
	# Un PC a souvent plusieurs cartes réseau (Wi-Fi, VPN, virtuelles) : la
	# diffusion globale n'en emprunte qu'une, on vise donc aussi chaque /24.
	var targets: Array[String] = ["255.255.255.255", "127.0.0.1"]
	for ip in local_addresses():
		targets.append(ip.get_slice(".", 0) + "." + ip.get_slice(".", 1) + "." + ip.get_slice(".", 2) + ".255")
	for t in targets:
		_socket.set_dest_address(t, PORT)
		_socket.put_packet(QUESTION.to_utf8_buffer())


func _read_answer(ip: String, text: String) -> void:
	var json := JSON.new()
	if json.parse(text) != OK or not json.data is Dictionary:
		return
	var d: Dictionary = json.data
	# Notre propre partie répond à la fois via 127.0.0.1 et l'adresse locale.
	if ip == "127.0.0.1" and games.keys().any(func(k: String) -> bool: return local_addresses().has(k)):
		return
	if local_addresses().has(ip):
		games.erase("127.0.0.1")
	games[ip] = {
		"name": str(d.get("name", "?")).left(24), "players": int(d.get("players", 0)),
		"max": int(d.get("max", 0)), "version": int(d.get("version", 0)),
		"seen": Time.get_ticks_msec(),
	}
	games_changed.emit()


func _forget_old() -> void:
	for ip: String in games.keys():
		if Time.get_ticks_msec() - games[ip]["seen"] > 3500:
			games.erase(ip)
			games_changed.emit()


static func local_addresses() -> Array[String]:
	var out: Array[String] = []
	for ip in IP.get_local_addresses():
		if ip.count(".") == 3 and not ip.begins_with("127.") and not ip.begins_with("169.254."):
			out.append(ip)
	return out
