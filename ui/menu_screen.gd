extends CenterContainer
## Écran d'accueil : pseudo, hébergement, parties trouvées sur le réseau.

signal name_changed(text: String)
signal host_pressed
signal join_pressed(address: String)
signal cancel_pressed

const Style = preload("res://ui/style.gd")

var name_edit: LineEdit
var _message: Label
var _games: VBoxContainer
var _address: LineEdit
var _form: VBoxContainer
var _cancel: Button


func _init() -> void:
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(720, 0)
	add_child(panel)
	var root := VBoxContainer.new()
	panel.add_child(root)

	var title := Style.label("BUPL COMBAT", 72, Style.ACCENT)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	root.add_child(title)

	_form = VBoxContainer.new()
	root.add_child(_form)
	_form.add_child(Style.label("Ton pseudo", 20, Color("aeb8d0")))
	name_edit = LineEdit.new()
	name_edit.max_length = 14
	name_edit.text_changed.connect(func(t: String) -> void: name_changed.emit(t))
	_form.add_child(name_edit)
	_form.add_child(Style.button("Héberger une partie", func() -> void: host_pressed.emit(), true))
	_form.add_child(HSeparator.new())
	_form.add_child(Style.label("Parties sur le réseau", 20, Color("aeb8d0")))
	_games = VBoxContainer.new()
	_games.custom_minimum_size.y = 120
	_form.add_child(_games)
	var row := HBoxContainer.new()
	_form.add_child(row)
	_address = LineEdit.new()
	_address.placeholder_text = "Ou adresse IP de l'hôte"
	_address.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_address.text_submitted.connect(func(_t: String) -> void: _join_typed())
	row.add_child(_address)
	row.add_child(Style.button("Rejoindre", _join_typed))
	_form.add_child(Style.button("Quitter", func() -> void: get_tree().quit()))

	_message = Style.label("", 22, Color("ffadad"))
	_message.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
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
		_games.add_child(Style.label("Recherche en cours…", 22, Color("8390ad")))
	for ip: String in games:
		var g: Dictionary = games[ip]
		var text := "Partie de %s   %d/%d   (%s)" % [g["name"], g["players"], g["max"], ip]
		var b := Style.button(text, func() -> void: join_pressed.emit(ip))
		if g["version"] != version:
			b.text += "   version différente"
			b.disabled = true
		_games.add_child(b)


func _join_typed() -> void:
	var address := _address.text.strip_edges()
	if address:
		join_pressed.emit(address)
