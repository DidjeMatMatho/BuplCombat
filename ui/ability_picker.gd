extends VBoxContainer
## Grille de choix des 3 pouvoirs. La sélection est toujours complète :
## choisir un nouveau pouvoir remplace le plus ancien.

signal changed(ids: Array[int])

const Abilities = preload("res://game/abilities.gd")
const Icons = preload("res://ui/icons.gd")
const Style = preload("res://ui/style.gd")

var selected: Array[int] = Abilities.DEFAULT.duplicate()
var _order: Array[int] = [0, 1, 2]      ## Emplacements, du plus ancien au plus récent.
var _cards: Array[Button] = []
var _hint: Label


func _init() -> void:
	add_child(Style.label("Tes 3 pouvoirs", 30, Style.ACCENT))
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	add_child(grid)
	for i in Abilities.LIST.size():
		var card := Button.new()
		card.custom_minimum_size = Vector2(164, 136)
		card.pressed.connect(_pick.bind(i))
		card.mouse_entered.connect(_describe.bind(i))
		card.focus_entered.connect(_describe.bind(i))
		card.draw.connect(_draw_card.bind(card, i))
		grid.add_child(card)
		_cards.append(card)
	_hint = Style.label("1 : clic gauche   2 : clic droit   3 : touche E", 22, Color("aeb8d0"))
	add_child(_hint)


func show_selection(ids: Array[int]) -> void:
	selected = ids.duplicate()
	for c in _cards:
		c.queue_redraw()


func _pick(ability: int) -> void:
	if selected.has(ability):
		return
	var slot: int = _order.pop_front()
	_order.append(slot)
	selected[slot] = ability
	for c in _cards:
		c.queue_redraw()
	changed.emit(selected)


func _describe(ability: int) -> void:
	_hint.text = "%s : %s" % [Abilities.LIST[ability]["name"], Abilities.LIST[ability]["desc"]]


func _draw_card(card: Button, ability: int) -> void:
	var slot := selected.find(ability)
	Icons.draw(card, ability, Vector2(card.size.x / 2, 52), 34)
	var font := card.get_theme_default_font()
	card.draw_string(font, Vector2(0, card.size.y - 16), Abilities.LIST[ability]["name"],
			HORIZONTAL_ALIGNMENT_CENTER, card.size.x, 20)
	if slot >= 0:
		var frame := Style.box(Color(Style.ACCENT, 0.12), 14, 0)
		frame.border_color = Style.ACCENT
		frame.set_border_width_all(4)
		card.draw_style_box(frame, Rect2(Vector2.ZERO, card.size))
		card.draw_circle(Vector2(22, 22), 15, Style.ACCENT, true, -1.0, true)
		card.draw_string(font, Vector2(7, 30), str(slot + 1), HORIZONTAL_ALIGNMENT_CENTER, 30, 22, Style.INK)
