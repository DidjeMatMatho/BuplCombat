extends SceneTree
## Parcourt les menus, les options et une manche. Les vrais réglages ne sont pas touchés.
##   godot --headless --path . --script res://tests/test_ui.gd

var ok := true


func check(what: String, cond: bool) -> void:
	print(("  ok    " if cond else "  ECHEC ") + what)
	ok = ok and cond


func key(code: Key, down := true) -> void:
	var e := InputEventKey.new()
	e.physical_keycode = code
	e.keycode = code
	e.pressed = down
	Input.parse_input_event(e)


func _initialize() -> void: _go.call_deferred()


func _go() -> void:
	var st := root.get_node("Settings")
	st.persistent = false
	st.reset_binds()
	var net := root.get_node("Net")
	var main = load("res://main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	var o = main._options
	main._open_options(main._menu)
	check("options ouvertes depuis le menu", o.visible and not main._menu.visible)
	o._show_page(3)
	o._listen("jump", false)
	key(KEY_K); await process_frame; await process_frame
	check("saut réassigné sur K (%s)" % st.bind_name("jump", false), st.bind_name("jump", false) == "K")
	key(KEY_K, false)
	key(KEY_SPACE)
	await process_frame; await process_frame
	check("l'ancienne touche ne saute plus", not Input.is_action_pressed("jump"))
	key(KEY_SPACE, false)
	await create_timer(0.3).timeout
	o._listen("jump", false)
	key(KEY_ESCAPE); await process_frame; await process_frame
	check("Échap annule l'écoute sans fermer", o.visible and st.bind_name("jump", false) == "K")
	key(KEY_ESCAPE, false)
	st.reset_binds()
	check("retour aux touches par défaut", st.bind_name("jump", false) == "Espace")
	st.set_value("master", 0.5); st.set_value("music", 0.0)
	check("volumes appliqués", absf(AudioServer.get_bus_volume_linear(0) - pow(0.5, 1.5)) < 0.02 and (AudioServer.is_bus_mute(AudioServer.get_bus_index("Musique")) or AudioServer.get_bus_volume_linear(AudioServer.get_bus_index("Musique")) < 0.01))
	for preset: String in o.Boil.PRESETS:
		for k: String in o.Boil.PRESETS[preset]: st.set_value(k, o.Boil.PRESETS[preset][k])
		await process_frame
		check("mouvement « %s » appliqué" % preset, is_equal_approx(main._view._boil.ground.get_shader_parameter("moving"), st.get_value("boil_ground")))
	st.set_value("fps", 60)
	check("limite d'images appliquée", Engine.max_fps == 60)
	key(KEY_ESCAPE); await process_frame; await process_frame
	key(KEY_ESCAPE, false)
	check("Échap ferme et rend le menu", not o.visible and main._menu.visible)
	main._host()
	net.add_bot()
	await process_frame
	for i in 3: await process_frame
	var lobby = main._lobby
	var pick = lobby._picker
	var spot: Vector2 = pick._cards[1].global_position
	var steady := true
	var long := []
	for id in pick.Abilities.LIST.size():
		pick._describe(id)
		for i in 2: await process_frame
		steady = steady and pick._cards[1].global_position == spot
		if pick._desc.get_line_count() > 2: long.append(pick._name.text)
	check("survoler un pouvoir ne décale rien", steady)
	check("descriptions sur deux lignes au plus %s" % [long], long.is_empty())
	for hat in lobby._look.Hats.LIST.size():
		lobby._look.show_look(hat, 0)
		for i in 2: await process_frame
		steady = steady and pick._cards[1].global_position == spot
	check("changer de chapeau ne décale rien", steady)
	pick._slot = 0
	pick._pick(17)
	pick._pick(17)
	check("le même pouvoir dans plusieurs emplacements", pick.selected.count(17) >= 2)
	check("chacun pour soi au départ, sans réglage de tir allié", net.team_count == 0 and not lobby._allies.visible)
	lobby._cycle_mode()
	await process_frame
	check("mode deux équipes affiché", net.team_count == 2 and lobby._allies.visible and net.team_of(1) >= 0)
	var before: int = net.team_of(1)
	var click := InputEventMouseButton.new()
	click.button_index = MOUSE_BUTTON_LEFT
	click.pressed = true
	click.position = Vector2(60.0 + lobby._bench_step() * (lobby._bench_order().find(1) + 0.5), 100)
	lobby._on_bench_input(click)
	check("cliquer sur un slime change son équipe", net.team_of(1) != before)
	lobby._allies.pressed.emit()
	check("tir allié activé", net.friendly_fire)
	while net.team_count: lobby._cycle_mode()
	net.set_friendly_fire(false)
	main._open_options(main._lobby)
	net.start_match()
	await process_frame
	check("le match qui démarre ferme les options", not o.visible and not main._lobby.visible and not main._menu.visible)
	main._pause.show(); main._open_options(main._pause); o._close()
	check("fermer les options en jeu rend la pause", main._pause.visible)
	main._pause.hide()
	for i in 135: await physics_frame
	key(KEY_1); for i in 8: await physics_frame
	check("émote visible", not main._view._bubbles.is_empty())
	key(KEY_1, false)
	net._sim.players[1].alive = false
	for i in 200: await physics_frame
	check("fin de manche : scores affichés", main._lobby.visible)
	main._lobby.leave_pressed.emit(); await process_frame
	check("quitter revient au menu", main._menu.visible and not main._lobby.visible)
	st.file = "user://test_settings.cfg"
	st.persistent = true
	st.set_value("quality", 1)
	st.save()
	st.persistent = false
	st.set_value("quality", 2)
	st._load()
	check("réglages relus après fermeture", st.get_value("quality") == 1)
	DirAccess.remove_absolute("user://test_settings.cfg")
	print("TOUT PASSE" if ok else "ECHEC")
	quit(0 if ok else 1)
