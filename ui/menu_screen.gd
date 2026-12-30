extends Control
## Écran d'accueil : pseudo, hébergement, parties trouvées sur le réseau.

signal name_changed(text: String)
signal host_pressed
signal join_pressed(address: String)
signal cancel_pressed
signal options_pressed

const Ink = preload("res://ui/ink.gd")
const Look = preload("res://ui/look_picker.gd")
const Style = preload("res://ui/style.gd")

var name_edit: LineEdit
var _message: Label
var _games: VBoxContainer
var _address: LineEdit
var _form: VBoxContainer
var _cancel: Button
var _scene: Control
var _clock := 0.0


func _init() -> void:
	_scene = Control.new()
	_scene.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_scene.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_scene.draw.connect(_draw_scene)
	add_child(_scene)

	# Tout tient à gauche, posé sur le décor.
	var root := VBoxContainer.new()
	root.position = Vector2(120, 400)
	root.custom_minimum_size = Vector2(620, 0)
	add_child(root)
	_form = VBoxContainer.new()
	_form.add_theme_constant_override("separation", 12)
	root.add_child(_form)
	var who := HBoxContainer.new()
	_form.add_child(who)
	who.add_child(Style.label("Tu t'appelles", 34))
	name_edit = LineEdit.new()
	name_edit.max_length = 14
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.add_theme_font_size_override("font_size", 34)
	name_edit.text_changed.connect(func(t: String) -> void: name_changed.emit(t))
	who.add_child(name_edit)
	_form.add_child(Style.button("Ouvrir une partie", func() -> void: host_pressed.emit(), true))
	var gap := Control.new()
	gap.custom_minimum_size.y = 10
	_form.add_child(gap)
	_form.add_child(Style.label("Ou aller chez quelqu'un", 34))
	_games = VBoxContainer.new()
	_games.custom_minimum_size.y = 96
	_form.add_child(_games)
	var row := HBoxContainer.new()
	_form.add_child(row)
	_address = LineEdit.new()
	_address.placeholder_text = "son adresse IP"
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.text_submitted.connect(func(_t: String) -> void: _join_typed())
	row.add_child(_address)
	row.add_child(Style.button("Y aller", _join_typed))
	var last := HBoxContainer.new()
	last.add_theme_constant_override("separation", 34)
	_form.add_child(last)
	last.add_child(Style.plain(Style.button("Options", func() -> void: options_pressed.emit())))
	last.add_child(Style.plain(Style.button("Quitter", func() -> void: get_tree().quit())))

	_message = Style.label("", 30, Style.ACCENT)
	_message.add_theme_stylebox_override("normal", Style.box(Style.PAPER, 12))
	_message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	root.add_child(_message)
	_cancel = Style.button("Annuler", func() -> void: cancel_pressed.emit())
	root.add_child(_cancel)
	set_connecting(false)
	show_games({}, 0)


func set_connecting(on: bool, message := "") -> void:
	_form.visible = not on
	_cancel.visible = on
	_message.text = message
	_message.visible = message != ""


func show_games(games: Dictionary, version: int) -> void:
	for c in _games.get_children():
		c.queue_free()
	if games.is_empty():
		_games.add_child(Style.label("Personne pour l'instant.", 28, Color("33594a")))
	for ip: String in games:
		var g: Dictionary = games[ip]
		var text := "Chez %s, %d sur %d" % [g["name"], g["players"], g["max"]]
		var b := Style.button(text, func() -> void: join_pressed.emit(ip))
		if g["version"] != version:
			b.text += " (autre version)"
			b.disabled = true
		_games.add_child(b)


func _join_typed() -> void:
	var address := _address.text.strip_edges()
	if address:
		join_pressed.emit(address)


func _process(delta: float) -> void:
	if visible:
		_clock += delta
		_scene.queue_redraw()


## Titre peint de travers, et trois slimes qui attendent sur leur plateforme.
func _draw_scene() -> void:
	var y := 0.0
	for word: Array in [["BUPL", 210, Vector2(112, 208), -0.035], ["COMBAT", 176, Vector2(120, 346), 0.012]]:
		var x := 0.0
		_scene.draw_set_transform(word[2], word[3])
		for pass_ in 2:
			x = 0.0
			for i in (word[0] as String).length():
				var letter: String = word[0][i]
				var at := Vector2(x, y + sin(i * 2.3) * 7.0)
				if pass_ == 0:
					_scene.draw_string_outline(Style.BOLD, at + Vector2(5, 9), letter, HORIZONTAL_ALIGNMENT_LEFT, -1, word[1], 30, Ink.INK)
				else:
					_scene.draw_string(Style.BOLD, at, letter, HORIZONTAL_ALIGNMENT_LEFT, -1, word[1], Color("f0c04a") if word[1] > 200 else Ink.PAPER)
				x += Style.BOLD.get_string_size(letter, HORIZONTAL_ALIGNMENT_LEFT, -1, word[1]).x + 4.0
	_scene.draw_set_transform(Vector2.ZERO)

	var ground := PackedVector2Array([Vector2(900, 850), Vector2(960, 800), Vector2(1400, 792), Vector2(1790, 806), Vector2(1850, 860), Vector2(1836, 930), Vector2(1760, 968), Vector2(1010, 972), Vector2(916, 936)])
	Ink.shape(_scene, ground, Color("6a4a3a"), 7.0)
	_scene.draw_colored_polygon(PackedVector2Array([Vector2(900, 850), Vector2(960, 800), Vector2(1400, 792), Vector2(1790, 806), Vector2(1850, 860), Vector2(1790, 852), Vector2(1700, 868),
			Vector2(1560, 838), Vector2(1430, 862), Vector2(1290, 832), Vector2(1160, 858), Vector2(1010, 836)]), Color("d3bd45"))
	for i in 6:
		Ink.stroke(_scene, Vector2(1010 + i * 128, 912 + i % 3 * 16), Vector2(1052 + i * 128, 902 + i % 3 * 16), 8.0, Color("83604c"))
	var mouse := _scene.get_local_mouse_position()
	# [couleur, chapeau, position, taille]
	for s: Array in [[5, 0, Vector2(1690, 742), 78.0], [2, 6, Vector2(1480, 706), 118.0], [0, 4, Vector2(1180, 660), 172.0]]:
		var c: Vector2 = s[2]
		Look.draw_slime(_scene, c, s[3], Net.COLORS[s[0]], s[1], _clock + s[0] * 1.7, (mouse - c).limit_length(260.0) / 260.0)
