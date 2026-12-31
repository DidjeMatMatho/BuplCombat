extends HBoxContainer
## Options : son, image, commandes et jeu. Tout s'applique immédiatement.

signal closed

const Boil = preload("res://game/boil.gd")
const Preview = preload("res://ui/motion_preview.gd")
const Style = preload("res://ui/style.gd")
const PAGES: Array[String] = ["Son", "Image", "Mouvement", "Commandes", "Jeu"]

var _tabs: Array[Button] = []
var _pages: Array[Control] = []
var _bind_buttons := {}         ## [action, manette] -> bouton
var _waiting: Array = []        ## [action, manette] en attente d'une touche.
var _hint: Label
var _preview: Preview
var _skip_frame := false


func _init() -> void:
	var panel := PanelContainer.new()
	add_child(panel)
	var root := VBoxContainer.new()
	root.custom_minimum_size = Vector2(1040, 0)
	panel.add_child(root)
	root.add_child(Style.title("Options"))
	var bar := HBoxContainer.new()
	root.add_child(bar)
	for i in PAGES.size():
		var b := Style.button(PAGES[i], _show_page.bind(i))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		bar.add_child(b)
		_tabs.append(b)
		var page := VBoxContainer.new()
		page.size_flags_vertical = Control.SIZE_EXPAND_FILL
		page.add_theme_constant_override("separation", 14 if i != 3 else 3)
		root.add_child(page)
		_pages.append(page)
	_build_sound(_pages[0])
	_build_video(_pages[1])
	_build_motion(_pages[2])
	_build_controls(_pages[3])
	_build_game(_pages[4])
	root.add_child(Style.button("C'est bon", _close, true))
	_preview = Preview.new()
	add_child(_preview)
	_show_page(0)


func open() -> void:
	show()
	_waiting = []
	_refresh_binds()
	_tabs[0].grab_focus()


func _close() -> void:
	_waiting = []
	hide()
	closed.emit()


func _show_page(index: int) -> void:
	for i in _pages.size():
		_pages[i].visible = i == index
		if i == index:
			Style.tint_button(_tabs[i], Style.ACCENT)
		else:
			Style.untint_button(_tabs[i])
	# En pleine manche, le vrai jeu est déjà visible à côté.
	_preview.visible = index == 2 and Net.phase != Net.Phase.PLAYING


# --- Pages -------------------------------------------------------------------

func _build_sound(page: Control) -> void:
	_slider(page, "Volume général", "master", 0.0, 1.0)
	_slider(page, "Musique", "music", 0.0, 1.0)
	_slider(page, "Bruitages", "sfx", 0.0, 1.0)
	_toggle(page, "Couper le son quand le jeu est en arrière-plan", "mute_unfocused")


func _build_video(page: Control) -> void:
	_choice(page, "Affichage", "window", ["Fenêtre", "Plein écran fenêtré", "Plein écran exclusif"])
	_choice(page, "Taille de la fenêtre", "size", Settings.SIZES.map(func(s: Vector2i) -> String: return "%d x %d" % [s.x, s.y]))
	_choice(page, "Qualité", "quality", ["Basse", "Moyenne", "Haute"])
	_choice(page, "Images par seconde", "fps", Settings.FPS.map(func(f: int) -> String: return "Illimité" if f == 0 else "%d" % f), Settings.FPS)
	_toggle(page, "Synchronisation verticale", "vsync")
	_toggle(page, "Flashs lumineux", "flashes")
	_toggle(page, "Afficher les images par seconde et la latence", "show_fps")


## Tout se voit en direct : aperçu à droite, ou manche en cours.
func _build_motion(page: Control) -> void:
	var row := HBoxContainer.new()
	page.add_child(row)
	for preset: String in Boil.PRESETS:
		var b := Style.button(preset, func() -> void:
			for key: String in Boil.PRESETS[preset]:
				Settings.set_value(key, Boil.PRESETS[preset][key]))
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(b)
	_slider(page, "Trait du décor", "boil_bg", 0.0, 1.0)
	_slider(page, "Trait du terrain", "boil_ground", 0.0, 1.0)
	_slider(page, "Trait des slimes et des effets", "boil_actors", 0.0, 1.0)
	_choice(page, "Rythme du trait", "boil_rate", ["Lent", "Moyen", "Rapide"])
	_slider(page, "Vagues", "water_motion", 0.0, 1.0)
	_slider(page, "Nuages, neige, feuilles, moulin", "decor_motion", 0.0, 1.0)
	_slider(page, "Secousses de l'écran", "shake", 0.0, 1.5)


func _build_controls(page: Control) -> void:
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 4)
	page.add_child(grid)
	for title: String in ["Action", "Clavier et souris", "Manette"]:
		grid.add_child(Style.label(title, 24, Style.SOFT))
	for action: String in Settings.ACTIONS:
		var l := Style.label(Settings.ACTIONS[action], 25)
		l.custom_minimum_size.x = 380
		grid.add_child(l)
		for pad: bool in [false, true]:
			if pad and action in ["left", "right", "up", "down"]:
				grid.add_child(Style.label("stick gauche", 24, Style.SOFT))
				continue
			var b := Style.button("", _listen.bind(action, pad))
			b.custom_minimum_size = Vector2(300, 34)
			b.add_theme_font_size_override("font_size", 26)
			for s: String in ["normal", "hover", "pressed"]:
				b.add_theme_stylebox_override(s, Style.box(Color.WHITE if s == "hover" else Style.PAPER, 3))
			grid.add_child(b)
			_bind_buttons[[action, pad]] = b
	_hint = Style.label("Clique sur une touche pour la changer. Échap : annuler.", 24, Style.SOFT)
	page.add_child(_hint)
	var row := HBoxContainer.new()
	page.add_child(row)
	row.add_child(Style.button("Touches par défaut", func() -> void:
		Settings.reset_binds()
		_refresh_binds()))
	_toggle(row, "Vibrations", "vibration")
	_slider(page, "Zone morte des sticks", "deadzone", 0.1, 0.7)


func _build_game(page: Control) -> void:
	_toggle(page, "Afficher les pseudos", "names")
	_toggle(page, "Afficher les éliminations", "kill_feed")
	_toggle(page, "Pointillés de visée", "aim_line")
	_slider(page, "Taille des pouvoirs à l'écran", "hud_scale", 0.7, 1.4)
	var tips := Style.label("On peut marcher tout autour d'une plateforme, même la tête en bas.\nEn gardant le saut appuyé, on va plus haut.\nL'aimant vole les missiles, les mines et les blocs des autres.\nLa fumée prend feu.", 26, Style.SOFT)
	page.add_child(tips)


# --- Lignes ------------------------------------------------------------------

func _row(page: Control, text: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	page.add_child(row)
	var l := Style.label(text, 32)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(l)
	return row


func _slider(page: Control, text: String, key: String, low: float, high: float) -> void:
	var row := _row(page, text)
	var s := HSlider.new()
	s.min_value = low
	s.max_value = high
	s.step = 0.05
	s.value = Settings.get_value(key)
	s.custom_minimum_size = Vector2(420, 34)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(s)
	var number := Style.label("%d %%" % roundi(s.value * 100), 32, Style.INK)
	number.custom_minimum_size.x = 90
	number.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	row.add_child(number)
	s.value_changed.connect(func(v: float) -> void:
		number.text = "%d %%" % roundi(v * 100)
		Settings.set_value(key, v))
	Settings.changed.connect(func(k: String) -> void:
		if k == key:
			s.set_value_no_signal(Settings.get_value(key))
			number.text = "%d %%" % roundi(s.value * 100))


func _toggle(page: Control, text: String, key: String) -> void:
	var row := _row(page, text)
	var b := Button.new()
	b.custom_minimum_size.x = 120
	var paint := func() -> void:
		var on: bool = Settings.get_value(key)
		b.text = "Oui" if on else "Non"
		if on:
			Style.tint_button(b, Color("4c7a48"))
		else:
			Style.untint_button(b)
	b.pressed.connect(func() -> void: Settings.set_value(key, not Settings.get_value(key)))
	Settings.changed.connect(func(k: String) -> void:
		if k == key:
			paint.call())
	paint.call()
	row.add_child(b)


## values : valeurs enregistrées, sinon l'indice du choix.
func _choice(page: Control, text: String, key: String, names: Array, stored: Array = []) -> void:
	var row := _row(page, text)
	var name_label := Style.label("", 32)
	name_label.custom_minimum_size.x = 300
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	var current := func() -> int:
		return maxi(0, stored.find(Settings.get_value(key))) if stored else int(Settings.get_value(key))
	var paint := func() -> void: name_label.text = names[current.call()]
	var move := func(by: int) -> void:
		var i := posmod(current.call() + by, names.size())
		Settings.set_value(key, stored[i] if stored else i)
	row.add_child(Style.button("‹", move.bind(-1)))
	row.add_child(name_label)
	row.add_child(Style.button("›", move.bind(1)))
	Settings.changed.connect(func(k: String) -> void:
		if k == key:
			paint.call())
	paint.call()


# --- Réassignation -----------------------------------------------------------

func _listen(action: String, pad: bool) -> void:
	if _skip_frame:
		return
	_waiting = [action, pad]
	_refresh_binds()
	_bind_buttons[[action, pad]].text = "Appuie…"
	_hint.text = "Appuie sur %s pour « %s ». Échap : annuler." % ["un bouton de la manette" if pad else "une touche ou un bouton de souris", Settings.ACTIONS[action]]


func is_listening() -> bool:
	return not _waiting.is_empty()


func _input(event: InputEvent) -> void:
	if not visible or _waiting.is_empty() or not event.is_pressed() or event.is_echo():
		return
	if not (event is InputEventKey or event is InputEventMouseButton or event is InputEventJoypadButton):
		return
	get_viewport().set_input_as_handled()
	if not (event is InputEventKey and event.physical_keycode == KEY_ESCAPE):
		if not Settings.rebind(_waiting[0], event, _waiting[1]):
			return
	_waiting = []
	# Le relâchement du même clic ne doit pas relancer l'écoute.
	_skip_frame = true
	get_tree().create_timer(0.15).timeout.connect(func() -> void: _skip_frame = false)
	_hint.text = "Clique sur une touche pour la changer. Échap : annuler."
	_refresh_binds()


func _refresh_binds() -> void:
	for key: Array in _bind_buttons:
		_bind_buttons[key].text = Settings.bind_name(key[0], key[1])
