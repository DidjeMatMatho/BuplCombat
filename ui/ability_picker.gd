extends VBoxContainer
## Choix des 3 pouvoirs, rangés par usage. La sélection est toujours complète :
## choisir un nouveau pouvoir remplace l'emplacement en cours.

signal changed(ids: Array[int])

const Abilities = preload("res://game/abilities.gd")
const Icons = preload("res://ui/icons.gd")
const Ink = preload("res://ui/ink.gd")
const Style = preload("res://ui/style.gd")

var selected: Array[int] = Abilities.DEFAULT.duplicate()
var _slot := 0                  ## Prochain emplacement remplacé.
var _cards := {}                ## Pouvoir -> bouton.
var _slots: Array[Button] = []
var _name: Label
var _desc: Label


func _init() -> void:
	add_theme_constant_override("separation", 2)
	var top := HBoxContainer.new()
	add_child(top)
	for i in Abilities.SLOTS:
		var b := Button.new()
		b.custom_minimum_size = Vector2(104, 112)
		b.pressed.connect(_choose_slot.bind(i))
		b.draw.connect(_draw_slot.bind(b, i))
		b.mouse_entered.connect(func() -> void: _describe(selected[i]))
		_clear(b)
		top.add_child(b)
		_slots.append(b)
	var words := VBoxContainer.new()
	words.add_theme_constant_override("separation", 0)
	words.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(words)
	_name = Style.title("", 46)
	words.add_child(_name)
	_desc = Style.label("", 31)
	_desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_desc.custom_minimum_size = Vector2(300, 66)
	words.add_child(_desc)
	var dice := Style.button("Au pif", shuffle)
	dice.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	top.add_child(dice)
	for f in Icons.FAMILIES.size():
		var family: Array = Icons.FAMILIES[f]
		add_child(Style.label(family[0], 36, Icons.TINTS[family[1][0]].darkened(0.25)))
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 0)
		add_child(row)
		for ability: int in family[1]:
			row.add_child(_card(ability))
		if f == 1:
			var gap := Control.new()
			gap.custom_minimum_size.x = 60
			row.add_child(gap)
			row.add_child(_card(Abilities.RANDOM))
	_describe(selected[0])


func _card(ability: int) -> Button:
	var card := Button.new()
	card.custom_minimum_size = Vector2(104, 142)
	card.pressed.connect(_pick.bind(ability))
	card.mouse_entered.connect(_describe.bind(ability))
	card.focus_entered.connect(_describe.bind(ability))
	card.draw.connect(_draw_card.bind(card, ability))
	_clear(card)
	_cards[ability] = card
	return card


## Pas de boîte autour des pouvoirs : l'icône suffit.
func _clear(b: Button) -> void:
	for s: String in ["normal", "hover", "pressed"]:
		b.add_theme_stylebox_override(s, StyleBoxEmpty.new())
	b.mouse_entered.connect(b.queue_redraw)
	b.mouse_exited.connect(b.queue_redraw)


func show_selection(ids: Array[int]) -> void:
	selected = ids.duplicate()
	_redraw()


func _choose_slot(slot: int) -> void:
	_slot = slot
	_describe(selected[slot])
	_redraw()


func _pick(ability: int) -> void:
	var other := selected.find(ability)
	if other == _slot:
		return
	# Déjà choisi ailleurs : on échange les deux emplacements.
	if other >= 0 and ability != Abilities.RANDOM:
		selected[other] = selected[_slot]
	selected[_slot] = ability
	_slot = (_slot + 1) % Abilities.SLOTS
	_redraw()
	changed.emit(selected)


func shuffle() -> void:
	selected = Abilities.random_set()
	_redraw()
	changed.emit(selected)


func _redraw() -> void:
	for c: Button in _cards.values() + _slots:
		c.queue_redraw()


func _describe(ability: int) -> void:
	var a: Dictionary = Abilities.LIST[ability]
	_name.text = a["name"]
	var extra := ""
	if Abilities.needs_ground(ability):
		extra += " Au sol seulement."
	if a["cd"] > 0.0:
		extra += " Recharge en %s s." % str(a["cd"]).trim_suffix(".0").replace(".", ",")
	_desc.text = "%s : %s%s" % [a["how"], (a["desc"] as String).left(1).to_lower() + (a["desc"] as String).substr(1), extra]


func _draw_slot(b: Button, i: int) -> void:
	var a := Vector2(4, 4 + i % 2 * 3)
	var paper := PackedVector2Array([a, a + Vector2(92, 2 - i), a + Vector2(90, 80), a + Vector2(-2 + i, 78)])
	Ink.shape(b, paper, Ink.PAPER, 5.5 if i == _slot else 2.5)
	Icons.draw(b, selected[i], a + Vector2(45, 39), 28)
	b.draw_string(b.get_theme_default_font(), Vector2(0, 109), Settings.bind_name("ability_%d" % i, false), HORIZONTAL_ALIGNMENT_CENTER, 100, 26, Ink.INK)


func _draw_card(card: Button, ability: int) -> void:
	var slot := selected.find(ability)
	var c := Vector2(card.size.x / 2, 50)
	card.draw_colored_polygon(Ink.blot(c, 48.0 if card.is_hovered() else 43.0, ability, 16), Ink.PAPER)
	Icons.draw(card, ability, c, 30)
	card.draw_string(card.get_theme_default_font(), Vector2(-20, 122), Abilities.LIST[ability]["name"], HORIZONTAL_ALIGNMENT_CENTER, card.size.x + 40, 25, Ink.INK)
	if slot >= 0:
		# Entouré à la main, avec un trait qui dépasse.
		var ring := PackedVector2Array()
		for i in 27:
			var t := -1.9 + i * TAU / 24.0
			ring.append(c + Vector2.from_angle(t) * Vector2(50 + i * 0.2, 47 + sin(i * 0.6 + ability) * 2.0))
		card.draw_polyline(ring, Style.ACCENT, 5.0, true)
