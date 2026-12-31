extends Node
## Autoload "Settings" : réglages du joueur, appliqués et enregistrés aussitôt.

signal changed(key: String)
signal binds_changed

## Augmenter quand un réglage par défaut doit remplacer celui déjà enregistré.
const FORMAT := 2
const FILE := "user://settings.cfg"
const FONT := "res://ui/fonts/LondrinaSolid-Regular.ttf"

const DEFAULTS := {
	"name": "Joueur", "hat": 0, "color": -1, "abilities": [1, 2, 3],
	"master": 0.8, "music": 0.5, "sfx": 0.9, "mute_unfocused": true,
	"window": 1, "size": 0, "vsync": true, "fps": 0, "quality": 2,
	"shake": 1.0, "boil_bg": 0.0, "boil_ground": 0.15, "boil_actors": 0.25, "boil_rate": 0, "water_motion": 0.5, "decor_motion": 0.6,
	"flashes": true, "show_fps": false,
	"vibration": true, "deadzone": 0.3, "aim_line": true,
	"names": true, "kill_feed": true, "hud_scale": 1.0,
}

const SIZES: Array[Vector2i] = [
	Vector2i(1280, 720), Vector2i(1600, 900), Vector2i(1920, 1080), Vector2i(2560, 1440), Vector2i(3840, 2160),
]
const FPS: Array[int] = [0, 30, 60, 75, 120, 144, 165, 240]

## Actions réassignables. L'ordre est celui de l'écran d'options.
const ACTIONS := {
	"left": "Gauche", "right": "Droite", "up": "Haut", "down": "Bas", "jump": "Sauter",
	"ability_0": "Pouvoir 1", "ability_1": "Pouvoir 2", "ability_2": "Pouvoir 3",
	"emote_0": "Émote : hé hé", "emote_1": "Émote : oups", "emote_2": "Émote : viens voir", "emote_3": "Émote : bien joué",
	"scores": "Voir les scores",
}

## Touches physiques : la position compte, donc ZQSD sur un clavier français
## et WASD sur un clavier américain. Forme : "k" touche, "m" souris, "b" bouton
## de manette, suivi du code.
const KEYS := {
	"left": "k%d" % KEY_A, "right": "k%d" % KEY_D, "up": "k%d" % KEY_W, "down": "k%d" % KEY_S,
	"jump": "k%d" % KEY_SPACE, "ability_0": "m%d" % MOUSE_BUTTON_LEFT, "ability_1": "m%d" % MOUSE_BUTTON_RIGHT,
	"ability_2": "k%d" % KEY_E, "emote_0": "k%d" % KEY_1, "emote_1": "k%d" % KEY_2,
	"emote_2": "k%d" % KEY_3, "emote_3": "k%d" % KEY_4, "scores": "k%d" % KEY_TAB,
}
const PADS := {
	"left": "", "right": "", "up": "", "down": "",
	"jump": "b%d" % JOY_BUTTON_A, "ability_0": "b%d" % JOY_BUTTON_X, "ability_1": "b%d" % JOY_BUTTON_B,
	"ability_2": "b%d" % JOY_BUTTON_RIGHT_SHOULDER, "emote_0": "b%d" % JOY_BUTTON_DPAD_UP,
	"emote_1": "b%d" % JOY_BUTTON_DPAD_DOWN, "emote_2": "b%d" % JOY_BUTTON_DPAD_LEFT,
	"emote_3": "b%d" % JOY_BUTTON_DPAD_RIGHT, "scores": "b%d" % JOY_BUTTON_BACK,
}
## Toujours actives en plus de la touche choisie.
const ARROWS := {"left": KEY_LEFT, "right": KEY_RIGHT, "up": KEY_UP, "down": KEY_DOWN}
const PAD_NAMES := {
	JOY_BUTTON_A: "A", JOY_BUTTON_B: "B", JOY_BUTTON_X: "X", JOY_BUTTON_Y: "Y",
	JOY_BUTTON_LEFT_SHOULDER: "LB", JOY_BUTTON_RIGHT_SHOULDER: "RB", JOY_BUTTON_BACK: "Select",
	JOY_BUTTON_START: "Start", JOY_BUTTON_LEFT_STICK: "L3", JOY_BUTTON_RIGHT_STICK: "R3",
	JOY_BUTTON_DPAD_UP: "Croix haut", JOY_BUTTON_DPAD_DOWN: "Croix bas",
	JOY_BUTTON_DPAD_LEFT: "Croix gauche", JOY_BUTTON_DPAD_RIGHT: "Croix droite",
}

var values := DEFAULTS.duplicate(true)
var keys := KEYS.duplicate()
var pads := PADS.duplicate()
## Faux pendant les tests automatiques, pour ne pas toucher aux réglages.
var persistent := true
var file := FILE                ## Les tests écrivent ailleurs.


func _ready() -> void:
	# Absente pendant le tout premier import du projet.
	if ResourceLoader.exists(FONT):
		ThemeDB.fallback_font = load(FONT)
	process_mode = Node.PROCESS_MODE_ALWAYS
	for bus: String in ["Musique", "Bruitages"]:
		AudioServer.add_bus()
		AudioServer.set_bus_name(AudioServer.bus_count - 1, bus)
		AudioServer.set_bus_send(AudioServer.bus_count - 1, "Master")
	AudioServer.add_bus_effect(0, AudioEffectHardLimiter.new())
	_load()
	apply_binds()
	for key: String in ["master", "music", "sfx", "vsync", "fps"]:
		_apply(key)
	# Le jeu démarre déjà en plein écran fenêtré (project.godot). On ne corrige que
	# si le joueur a choisi autre chose.
	var windowed := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_WINDOWED
	if values["window"] == 2 or (values["window"] == 0 and (not windowed or values["size"] != 0)):
		_apply("window")


func get_value(key: String) -> Variant:
	return values[key]


func set_value(key: String, value: Variant) -> void:
	if values[key] == value:
		return
	values[key] = value
	_apply(key)
	changed.emit(key)
	save()


func quality() -> int:
	return values["quality"]


func toggle_fullscreen() -> void:
	set_value("window", 0 if values["window"] != 0 else 1)


func _apply(key: String) -> void:
	match key:
		"master", "music", "sfx":
			var bus: int = {"master": 0, "music": 1, "sfx": 2}[key]
			AudioServer.set_bus_volume_db(bus, linear_to_db(maxf(0.0001, pow(values[key], 1.5))))
			AudioServer.set_bus_mute(bus, values[key] <= 0.0)
		"vsync":
			DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if values[key] else DisplayServer.VSYNC_DISABLED)
		"fps":
			Engine.max_fps = values[key]
		"window":
			var modes := [DisplayServer.WINDOW_MODE_WINDOWED, DisplayServer.WINDOW_MODE_FULLSCREEN, DisplayServer.WINDOW_MODE_EXCLUSIVE_FULLSCREEN]
			DisplayServer.window_set_mode(modes[values[key]])
			if values[key] == 0:
				_apply("size")
		"size":
			if values["window"] == 0:
				var screen := DisplayServer.screen_get_usable_rect(DisplayServer.window_get_current_screen())
				var wanted: Vector2i = SIZES[values["size"]]
				# Jamais plus grand que l'écran.
				var fit := minf(1.0, minf(float(screen.size.x) / wanted.x, float(screen.size.y) / wanted.y))
				var size := Vector2i(Vector2(wanted) * fit)
				DisplayServer.window_set_size(size)
				DisplayServer.window_set_position(screen.position + (screen.size - size) / 2)


func _notification(what: int) -> void:
	if not is_node_ready() or not values["mute_unfocused"]:
		return
	if what == NOTIFICATION_APPLICATION_FOCUS_OUT:
		AudioServer.set_bus_mute(0, true)
	elif what == NOTIFICATION_APPLICATION_FOCUS_IN:
		AudioServer.set_bus_mute(0, values["master"] <= 0.0)


# --- Commandes ---------------------------------------------------------------

func apply_binds() -> void:
	for action: String in ACTIONS:
		if InputMap.has_action(action):
			InputMap.action_erase_events(action)
		else:
			InputMap.add_action(action)
		var codes: Array[String] = [keys[action], pads[action]]
		if ARROWS.has(action):
			codes.append("k%d" % ARROWS[action])
		for code in codes:
			var event := _decode(code)
			if event:
				InputMap.action_add_event(action, event)
	binds_changed.emit()


## Renvoie false si l'événement ne convient pas (mauvais périphérique).
func rebind(action: String, event: InputEvent, pad: bool) -> bool:
	var code := ""
	if pad and event is InputEventJoypadButton:
		code = "b%d" % event.button_index
	elif not pad and event is InputEventKey:
		code = "k%d" % event.physical_keycode
	elif not pad and event is InputEventMouseButton:
		code = "m%d" % event.button_index
	if code == "":
		return false
	# Une touche déjà prise est échangée, pour ne jamais laisser de doublon.
	var table: Dictionary = pads if pad else keys
	for other: String in table:
		if other != action and table[other] == code:
			table[other] = table[action]
	table[action] = code
	apply_binds()
	save()
	return true


func reset_binds() -> void:
	keys = KEYS.duplicate()
	pads = PADS.duplicate()
	apply_binds()
	save()


func bind_name(action: String, pad: bool) -> String:
	var code: String = (pads if pad else keys)[action]
	if code == "":
		return "—"
	var number := int(code.substr(1))
	match code[0]:
		"m":
			return {1: "Clic G", 2: "Clic D", 3: "Molette", 4: "Molette ↑", 5: "Molette ↓", 8: "Souris 4", 9: "Souris 5"}.get(number, "Souris %d" % number)
		"b":
			return PAD_NAMES.get(number, "Bouton %d" % number)
	var label := DisplayServer.keyboard_get_label_from_physical(number as Key) if DisplayServer.get_name() != "headless" else number
	return {KEY_SPACE: "Espace", KEY_TAB: "Tab", KEY_SHIFT: "Maj", KEY_CTRL: "Ctrl"}.get(number, OS.get_keycode_string(label as Key))


func _decode(code: String) -> InputEvent:
	if code.length() < 2:
		return null
	var number := int(code.substr(1))
	match code[0]:
		"k":
			var k := InputEventKey.new()
			k.physical_keycode = number as Key
			return k
		"m":
			var m := InputEventMouseButton.new()
			m.button_index = number as MouseButton
			return m
		"b":
			var b := InputEventJoypadButton.new()
			b.device = -1
			b.button_index = number as JoyButton
			return b
	return null


func rumble(weak: float, strong: float, time: float) -> void:
	if values["vibration"]:
		for pad in Input.get_connected_joypads():
			Input.start_joy_vibration(pad, weak, strong, time)


# --- Fichier -----------------------------------------------------------------

func _load() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(file) != OK:
		return
	# Ancien format : seul le pseudo était enregistré.
	values["name"] = str(cfg.get_value("player", "name", values["name"]))
	for key: String in DEFAULTS:
		var v: Variant = cfg.get_value("settings", key, values[key])
		if typeof(v) == typeof(DEFAULTS[key]):
			values[key] = v
	# Avant le format 2, le mode fenêtre était le défaut et non un choix.
	if int(cfg.get_value("meta", "format", 1)) < 2:
		values["window"] = DEFAULTS["window"]
	values["size"] = clampi(values["size"], 0, SIZES.size() - 1)
	values["window"] = clampi(values["window"], 0, 2)
	values["quality"] = clampi(values["quality"], 0, 2)
	values["boil_rate"] = clampi(values["boil_rate"], 0, 2)
	for action: String in ACTIONS:
		keys[action] = str(cfg.get_value("keys", action, keys[action]))
		pads[action] = str(cfg.get_value("pads", action, pads[action]))


func save() -> void:
	if not persistent:
		return
	var cfg := ConfigFile.new()
	cfg.set_value("meta", "format", FORMAT)
	for key: String in values:
		cfg.set_value("settings", key, values[key])
	for action: String in ACTIONS:
		cfg.set_value("keys", action, keys[action])
		cfg.set_value("pads", action, pads[action])
	cfg.save(file)
