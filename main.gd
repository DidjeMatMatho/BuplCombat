extends Node2D
## Point d'entrée : relie les écrans, les commandes et le réseau.
##
## Options de test (après "--" sur la ligne de commande) :
##   --host  --join=IP  --bots=N  --start  --name=Pseudo

const LobbyScreen = preload("res://ui/lobby_screen.gd")
const MenuScreen = preload("res://ui/menu_screen.gd")
const Music = preload("res://game/music.gd")
const SettingsScreen = preload("res://ui/settings_screen.gd")
const Style = preload("res://ui/style.gd")
const View = preload("res://game/view.gd")

var _view: View
var _menu: MenuScreen
var _lobby: LobbyScreen
var _pause: CenterContainer
var _options: SettingsScreen
var _music: Music


func _ready() -> void:
	_view = View.new()
	add_child(_view)
	_music = Music.new()
	add_child(_music)
	var layer := CanvasLayer.new()
	layer.layer = 3
	add_child(layer)
	_menu = MenuScreen.new()
	_lobby = LobbyScreen.new()
	_pause = _make_pause()
	_options = SettingsScreen.new()
	for screen: Control in [_menu, _lobby, _pause, _options]:
		screen.theme = Style.make()
		layer.add_child(screen)
		screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	_menu.name_changed.connect(func(t: String) -> void:
		Net.my_name = t
		Settings.set_value("name", t))
	_menu.host_pressed.connect(_host)
	_menu.join_pressed.connect(_join)
	_menu.cancel_pressed.connect(func() -> void: Net.leave())
	_menu.options_pressed.connect(_open_options.bind(_menu))
	_lobby.options_pressed.connect(_open_options.bind(_lobby))
	_lobby.leave_pressed.connect(func() -> void: Net.leave())
	Net.discovery.games_changed.connect(func() -> void:
		_menu.show_games(Net.discovery.games, Net.VERSION))
	Net.phase_changed.connect(_on_phase_changed)
	Net.players_changed.connect(_lobby.refresh_players)
	Net.session_ended.connect(_show_menu)

	_options.closed.connect(_on_options_closed)
	_options.hide()
	_menu.name_edit.text = Settings.get_value("name")
	Net.my_name = Settings.get_value("name")
	Net.my_hat = Settings.get_value("hat")
	Net.my_color = Settings.get_value("color")
	Net.my_abilities = Net.Abilities.sanitize(Settings.get_value("abilities"))
	get_tree().node_added.connect(_on_node_added)
	for b in layer.find_children("*", "Button", true, false):
		_on_node_added(b)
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
	_options.hide()
	_music.play("calme")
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
	_options.hide()
	_menu.hide()
	_pause.hide()
	_lobby.visible = not playing
	if playing:
		_view.reset()
		get_viewport().gui_release_focus()
		_music.play("baston")
	else:
		_lobby.refresh()
		_view.reset()
		_music.play("calme")
		if Net.shares_win(Net.my_id(), "winner") or Net.phase_info.get("champion", 0) != 0:
			_view.sfx.play("win")
	Input.set_default_cursor_shape(Input.CURSOR_CROSS if playing else Input.CURSOR_ARROW)


func _make_pause() -> CenterContainer:
	var center := CenterContainer.new()
	var panel := PanelContainer.new()
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.custom_minimum_size.x = 420
	panel.add_child(box)
	box.add_child(Style.title("Ça continue sans toi", 46))
	box.add_child(Style.button("Reprendre", func() -> void: _pause.hide(), true))
	box.add_child(Style.button("Options", func() -> void: _open_options(_pause)))
	box.add_child(Style.button("Quitter la partie", func() -> void: Net.leave()))
	box.add_child(Style.label("F11 plein écran, M couper le son", 24, Style.SOFT))
	return center


# --- Commandes ---------------------------------------------------------------

func _input(event: InputEvent) -> void:
	if event is InputEventJoypadButton or (event is InputEventJoypadMotion and absf(event.axis_value) > 0.5):
		_view.using_pad = true
	elif event is InputEventKey or event is InputEventMouse:
		_view.using_pad = false
	if event.is_action_pressed("ui_cancel") and event is InputEventKey \
			or event is InputEventJoypadButton and event.pressed and event.button_index == JOY_BUTTON_START:
		if _options.visible:
			_options._close()
		elif Net.phase == Net.Phase.PLAYING:
			_pause.visible = not _pause.visible
			if _pause.visible:
				Style.focus_first(_pause)
			else:
				get_viewport().gui_release_focus()
	elif event is InputEventKey and event.pressed and not event.echo:
		if event.keycode == KEY_F11:
			Settings.toggle_fullscreen()
		elif event.keycode == KEY_M and Net.phase == Net.Phase.PLAYING:
			AudioServer.set_bus_mute(0, not AudioServer.is_bus_mute(0))


func _physics_process(_delta: float) -> void:
	if Net.phase != Net.Phase.PLAYING:
		return
	# La musique accélère quand l'eau monte.
	var state := _view.state()
	if not state.is_empty():
		_music.play("baston", 1.09 if state["water"] < Net.Sim.WATER_START - 1.0 and state["freeze"] <= 0.0 else 0.55 if state["freeze"] > 0.0 else 1.0)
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
		# Au stick, pas de curseur : on vise loin devant.
		_view.reach = 700.0
	else:
		var cursor := _view.get_local_mouse_position() - _view.my_position()
		_view.aim = cursor.angle()
		_view.reach = cursor.length()

	var buttons := 0
	if _pause.visible or _options.visible:
		move = Vector2.ZERO
	else:
		for i in 4:
			var action := "jump" if i == 0 else "ability_%d" % (i - 1)
			# just_pressed rattrape un appui plus court qu'une image.
			if Input.is_action_pressed(action) or Input.is_action_just_pressed(action):
				buttons |= 1 << i
		for i in 4:
			if Input.is_action_pressed("emote_%d" % i):
				buttons |= 16 << i
	Net.send_input(move, _view.aim, _view.reach, buttons)


func _stick(x: JoyAxis, y: JoyAxis) -> Vector2:
	for pad in Input.get_connected_joypads():
		var v := Vector2(Input.get_joy_axis(pad, x), Input.get_joy_axis(pad, y))
		if v.length() > float(Settings.get_value("deadzone")):
			return v.limit_length(1.0)
	return Vector2.ZERO


# --- Interface ---------------------------------------------------------------

func _open_options(from: Control) -> void:
	from.hide()
	_options.open()


## La phase a pu changer pendant que les options étaient ouvertes.
func _on_options_closed() -> void:
	match Net.phase:
		Net.Phase.NONE: _menu.show()
		Net.Phase.PLAYING: _pause.show()
		_: _lobby.show()


## Petits sons sur tous les boutons, y compris ceux créés plus tard.
func _on_node_added(node: Node) -> void:
	if node is Button:
		node.mouse_entered.connect(func() -> void: _view.sfx.play("hover"))
		node.pressed.connect(func() -> void: _view.sfx.play("click"))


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
