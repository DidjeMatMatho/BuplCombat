extends Node2D
## Point d'entrée : relie les écrans, les commandes et le réseau.
##
## Options de test (après "--" sur la ligne de commande) :
##   --host  --join=IP  --bots=N  --start  --name=Pseudo

const LobbyScreen = preload("res://ui/lobby_screen.gd")
const MenuScreen = preload("res://ui/menu_screen.gd")
const Style = preload("res://ui/style.gd")
const View = preload("res://game/view.gd")

const SETTINGS := "user://settings.cfg"
const STICK_DEADZONE := 0.35

var _view: View
var _menu: MenuScreen
var _lobby: LobbyScreen
var _pause: CenterContainer


func _ready() -> void:
	_setup_input()
	_view = View.new()
	add_child(_view)
	var layer := CanvasLayer.new()
	add_child(layer)
	_menu = MenuScreen.new()
	_lobby = LobbyScreen.new()
	_pause = _make_pause()
	for screen: Control in [_menu, _lobby, _pause]:
		screen.theme = Style.make()
		layer.add_child(screen)
		screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_menu.name_changed.connect(func(t: String) -> void:
		Net.my_name = t
		_save_settings())
	_menu.host_pressed.connect(_host)
	_menu.join_pressed.connect(_join)
	_menu.cancel_pressed.connect(func() -> void: Net.leave())
	_lobby.leave_pressed.connect(func() -> void: Net.leave())
	Net.discovery.games_changed.connect(func() -> void:
		_menu.show_games(Net.discovery.games, Net.VERSION))
	Net.phase_changed.connect(_on_phase_changed)
	Net.players_changed.connect(_lobby.refresh_players)
	Net.session_ended.connect(_show_menu)

	_load_settings()
	_show_menu("")
	_apply_command_line()


# --- Écrans ------------------------------------------------------------------

func _show_menu(reason: String) -> void:
	_view.reset()
	_menu.show()
	_menu.set_connecting(false, reason)
	_menu.show_games({}, Net.VERSION)
	_lobby.hide()
	_pause.hide()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	Net.discovery.start_search()


func _host() -> void:
	var problem := Net.host()
	if problem:
		_show_menu(problem)


func _join(address: String) -> void:
	Net.discovery.stop()
	_menu.set_connecting(true, "Connexion à %s…" % address)
	var problem := Net.join(address)
	if problem:
		_show_menu(problem)


func _on_phase_changed() -> void:
	var playing := Net.phase == Net.Phase.PLAYING
	_menu.hide()
	_pause.hide()
	_lobby.visible = not playing
	if playing:
		_view.reset()
		get_viewport().gui_release_focus()
	else:
		_lobby.refresh()
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if playing else Input.CURSOR_ARROW)


func _make_pause() -> CenterContainer:
	var center := CenterContainer.new()
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 420
	panel.add_child(box)
	box.add_child(Style.label("Menu (la partie continue)", 26, Style.ACCENT))
	box.add_child(Style.button("Reprendre", func() -> void: _pause.hide(), true))
	box.add_child(Style.button("Quitter la partie", func() -> void: Net.leave()))
	box.add_child(Style.label("F11 : plein écran     M : couper le son", 20, Color("aeb8d0")))
	return center


# --- Commandes ---------------------------------------------------------------

## Touches physiques : la position des touches compte, donc ZQSD sur un clavier
## français et WASD sur un clavier américain.
func _setup_input() -> void:
	_bind("left", [_key(KEY_A), _key(KEY_LEFT)])
	_bind("right", [_key(KEY_D), _key(KEY_RIGHT)])
	_bind("up", [_key(KEY_W), _key(KEY_UP)])
	_bind("down", [_key(KEY_S), _key(KEY_DOWN)])
	_bind("jump", [_key(KEY_SPACE), _pad(JOY_BUTTON_A)])
	_bind("ability_0", [_mouse(MOUSE_BUTTON_LEFT), _pad(JOY_BUTTON_X)])
	_bind("ability_1", [_mouse(MOUSE_BUTTON_RIGHT), _pad(JOY_BUTTON_B)])
	_bind("ability_2", [_key(KEY_E), _pad(JOY_BUTTON_RIGHT_SHOULDER)])


func _bind(action: String, events: Array) -> void:
	InputMap.add_action(action)
	for e: InputEvent in events:
		InputMap.action_add_event(action, e)


func _key(code: Key) -> InputEventKey:
	var e := InputEventKey.new()
	e.physical_keycode = code
	return e


func _mouse(button: MouseButton) -> InputEventMouseButton:
	var e := InputEventMouseButton.new()
	e.button_index = button
	return e


func _pad(button: JoyButton) -> InputEventJoypadButton:
	var e := InputEventJoypadButton.new()
	e.device = -1
	e.button_index = button
	return e


func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_view.using_pad = true
	elif event is InputEventKey or event is InputEventMouse:
		_view.using_pad = false
	if event.is_action_pressed("ui_cancel") and event is InputEventKey \
			or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		if Net.phase == Net.Phase.PLAYING:
			_pause.visible = not _pause.visible
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			var full := DisplayServer.window_get_mode() == DisplayServer.WINDOW_MODE_FULLSCREEN
			DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED if full else DisplayServer.WINDOW_MODE_FULLSCREEN)
		elif event.keycode == KEY_M and Net.phase == Net.Phase.PLAYING:
			AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))


func _physics_process(_delta: float) -> void:
	if Net.phase != Net.Phase.PLAYING:
		return
	var stick := _stick(JOY_AXIS_LEFT_X, JOY_AXIS_LEFT_Y)
	var move := Input.get_vector("left", "right", "up", "down")
	if stick != Vector2.ZERO:
		move = stick
	if _view.using_pad:
		var look := _stick(JOY_AXIS_RIGHT_X, JOY_AXIS_RIGHT_Y)
		if look == Vector2.ZERO:
			look = stick
		if look != Vector2.ZERO:
			_view.aim = look.angle()
	else:
		_view.aim = (_view.get_local_mouse_position() - _view.my_position()).angle()

	var buttons := 0
	if _pause.visible:
		move = Vector2.ZERO
	else:
		for i in 4:
			var action := "jump" if i == 0 else "ability_%d" % (i - 1)
			# just_pressed rattrape un appui plus court qu'une image.
			if Input.is_action_pressed(action) or Input.is_action_just_pressed(action):
				buttons |= 1 << i
	Net.send_input(move, _view.aim, buttons)


func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	for pad in Input.get_connected_joypads():
		var v := Vector2(Input.get_joy_axis(pad, x), Input.get_joy_axis(pad, y))
		if v.length() > STICK_DEADZONE:
			return v.limit_length(1.0)
	return Vector2.ZERO


# --- Réglages ----------------------------------------------------------------

func _load_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.load(SETTINGS)
	Net.my_name = str(cfg.get_value("player", "name", "Joueur"))
	_menu.name_edit.text = Net.my_name


func _save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("player", "name", Net.my_name)
	cfg.save(SETTINGS)


func _apply_command_line() -> void:
	var args := {}
	for a in OS.get_cmdline_user_args():
		args[a.get_slice("=", 0)] = a.get_slice("=", 1)
	if args.has("--name"):
		Net.my_name = args["--name"]
	if args.has("--join"):
		_join(args["--join"])
	elif args.has("--host"):
		_host()
		for i in int(args.get("--bots", "0")):
			Net.add_bot()
		if args.has("--start"):
			Net.start_match()
