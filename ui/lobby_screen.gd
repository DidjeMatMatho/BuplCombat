extends CenterContainer
## Salon avant le match et tableau des scores entre deux manches.

signal leave_pressed

const Discovery = preload("res://net/lan_discovery.gd")
const Picker = preload("res://ui/ability_picker.gd")
const Style = preload("res://ui/style.gd")

var _title: Label
var _subtitle: Label
var _list: VBoxContainer
var _host_box: VBoxContainer
var _bot_row: HBoxContainer
var _target_row: HBoxContainer
var _target: Label
var _start: Button
var _picker: Picker
var _countdown := 0.0


func _init() -> void:
	var panel := PanelContainer.new()
	add_child(panel)
	var root := VBoxContainer.new()
	panel.add_child(root)
	_title = Style.label("", 48, Style.ACCENT)
	root.add_child(_title)
	_subtitle = Style.label("", 22, Color("aeb8d0"))
	root.add_child(_subtitle)

	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 48)
	root.add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(480, 0)
	columns.add_child(left)
	_list = VBoxContainer.new()
	_list.add_theme_constant_override("separation", 5)
	_list.custom_minimum_size.y = 460
	left.add_child(_list)

	_host_box = VBoxContainer.new()
	left.add_child(_host_box)
	_bot_row = HBoxContainer.new()
	_host_box.add_child(_bot_row)
	_bot_row.add_child(Style.button("+ Bot", func() -> void: Net.add_bot()))
	_bot_row.add_child(Style.button("− Bot", func() -> void: Net.remove_bot()))
	_target_row = HBoxContainer.new()
	_host_box.add_child(_target_row)
	_target_row.add_child(Style.button("−", _change_target.bind(-1)))
	_target = Style.label("")
	_target_row.add_child(_target)
	_target_row.add_child(Style.button("+", _change_target.bind(1)))
	_start = Style.button("", _on_start, true)
	_host_box.add_child(_start)
	left.add_child(Style.button("Quitter la partie", func() -> void: leave_pressed.emit()))

	_picker = Picker.new()
	_picker.changed.connect(func(ids: Array[int]) -> void: Net.choose_abilities(ids))
	columns.add_child(_picker)


func refresh() -> void:
	var info := Net.phase_info
	var lobby := Net.phase == Net.Phase.LOBBY
	var champion: int = info.get("champion", 0)
	var winner: int = info.get("winner", 0)
	if champion != 0:
		_title.text = "%s remporte le match !" % _name_of(champion)
	elif lobby:
		_title.text = "Salon"
	elif winner != 0:
		_title.text = "%s gagne la manche %d" % [_name_of(winner), info["round"]]
	else:
		_title.text = "Manche %d : personne ne survit" % info.get("round", 0)
	_countdown = info.get("ends_in", 0.0)
	_update_subtitle()

	_host_box.visible = Net.is_host()
	_bot_row.visible = lobby
	_target_row.visible = lobby
	_start.text = "Lancer le match" if lobby else "Passer l'attente"
	_picker.show_selection(Net.my_abilities)
	_change_target(0)
	refresh_players()


func refresh_players() -> void:
	for c in _list.get_children():
		_list.remove_child(c)
		c.queue_free()
	var ids := Net.players.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return Net.players[a]["score"] > Net.players[b]["score"])
	for id: int in ids:
		var p: Dictionary = Net.players[id]
		var row := HBoxContainer.new()
		var dot := Panel.new()
		dot.custom_minimum_size = Vector2(28, 28)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.add_theme_stylebox_override("panel", Style.box(Net.COLORS[p["color"]], 14, 0))
		row.add_child(dot)
		var who := Style.label(p["name"] + ("  (toi)" if id == Net.my_id() else ""))
		who.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(who)
		row.add_child(Style.label(str(p["score"]), 26, Style.ACCENT))
		_list.add_child(row)


func _process(delta: float) -> void:
	if visible and _countdown > 0.0:
		_countdown = maxf(0.0, _countdown - delta)
		_update_subtitle()


func _update_subtitle() -> void:
	if Net.phase == Net.Phase.INTERMISSION:
		_subtitle.text = "Change tes pouvoirs si tu veux. Suite dans %d s." % ceili(_countdown)
	elif Net.is_host():
		var ips := Discovery.local_addresses()
		_subtitle.text = "Tes amis voient la partie dans leur menu. Sinon, ton adresse : %s" % " ou ".join(ips)
	else:
		_subtitle.text = "En attente de l'hôte…"


func _change_target(by: int) -> void:
	Net.target_score = clampi(Net.target_score + by, 1, 20)
	_target.text = "Victoire en %d manches" % Net.target_score


func _on_start() -> void:
	if Net.phase == Net.Phase.LOBBY:
		Net.start_match()
	else:
		Net.skip_intermission()


func _name_of(id: int) -> String:
	return Net.players[id]["name"] if Net.players.has(id) else "Un joueur parti"
