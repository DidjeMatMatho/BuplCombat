extends Control
## Salon avant le match et tableau des scores entre deux manches.

signal leave_pressed
signal options_pressed

const Ink = preload("res://ui/ink.gd")
const Discovery = preload("res://net/lan_discovery.gd")
const Look = preload("res://ui/look_picker.gd")
const Picker = preload("res://ui/ability_picker.gd")
const Style = preload("res://ui/style.gd")

const CHAOS: Array[String] = ["Manches bizarres : jamais", "Manches bizarres : parfois", "Manches bizarres : toujours"]
const LEVELS: Array[String] = ["Bots mous", "Bots corrects", "Bots méchants"]

var _title: Label
var _subtitle: Label
var _bench: Control            ## Les joueurs, alignés en bas de l'écran.
var _host_box: VBoxContainer
var _match_box: VBoxContainer
var _target: Label
var _chaos: Button
var _level: Button
var _start: Button
var _picker: Picker
var _look: Look
var _countdown := 0.0
var _clock := 0.0


func _init() -> void:
	var panel := PanelContainer.new()
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.offset_left = -12
	panel.offset_top = -12
	panel.offset_right = 12
	panel.offset_bottom = -282
	add_child(panel)
	_bench = Control.new()
	_bench.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_bench.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_bench.draw.connect(_draw_bench)
	add_child(_bench)
	var columns := HBoxContainer.new()
	columns.add_theme_constant_override("separation", 70)
	panel.add_child(columns)

	var left := VBoxContainer.new()
	left.custom_minimum_size = Vector2(560, 0)
	left.add_theme_constant_override("separation", 12)
	columns.add_child(left)
	_title = Style.title("", 78)
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_title)
	_subtitle = Style.label("", 28)
	_subtitle.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	left.add_child(_subtitle)
	var push := Control.new()
	push.size_flags_vertical = Control.SIZE_EXPAND_FILL
	left.add_child(push)

	_host_box = VBoxContainer.new()
	left.add_child(_host_box)
	_match_box = VBoxContainer.new()
	_host_box.add_child(_match_box)
	var bots := HBoxContainer.new()
	_match_box.add_child(bots)
	bots.add_child(Style.button("−", func() -> void: Net.remove_bot()))
	_level = _wide(Style.button("", _cycle_level))
	bots.add_child(_level)
	bots.add_child(Style.button("+", func() -> void: Net.add_bot()))
	var goal := HBoxContainer.new()
	_match_box.add_child(goal)
	goal.add_child(Style.button("−", _change_target.bind(-1)))
	_target = Style.label("")
	_target.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	goal.add_child(_wide(_target))
	goal.add_child(Style.button("+", _change_target.bind(1)))
	_chaos = Style.button("", _cycle_chaos)
	_match_box.add_child(_chaos)
	_start = Style.button("", _on_start, true)
	_host_box.add_child(_start)
	var row := HBoxContainer.new()
	left.add_child(row)
	row.add_child(Style.plain(Style.button("Options", func() -> void: options_pressed.emit())))
	row.add_child(Style.plain(Style.button("Quitter la partie", func() -> void: leave_pressed.emit())))

	var right := VBoxContainer.new()
	columns.add_child(right)
	_picker = Picker.new()
	_picker.changed.connect(func(ids: Array[int]) -> void:
		Net.choose_abilities(ids)
		Settings.set_value("abilities", Array(Net.my_abilities)))
	right.add_child(_picker)
	_look = Look.new()
	_look.changed.connect(func(hat: int, color: int) -> void:
		Net.choose_look(hat, color)
		Settings.set_value("hat", hat)
		Settings.set_value("color", color))
	left.add_child(_look)
	left.move_child(_look, 2)


func _wide(c: Control) -> Control:
	c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return c


func refresh() -> void:
	var info := Net.phase_info
	var lobby := Net.phase == Net.Phase.LOBBY
	var champion: int = info.get("champion", 0)
	var winner: int = info.get("winner", 0)
	if champion != 0:
		_title.text = "%s a gagné le match" % _name_of(champion)
	elif lobby:
		_title.text = "Salon"
	elif winner != 0:
		_title.text = "%s gagne la manche %d" % [_name_of(winner), info["round"]]
	else:
		_title.text = "Manche %d : tout le monde est mort" % info.get("round", 0)
	_countdown = info.get("ends_in", 0.0)
	_update_subtitle()

	_host_box.visible = Net.is_host()
	_match_box.visible = lobby
	_start.text = "C'est parti" if lobby else "Suite"
	_picker.show_selection(Net.my_abilities)
	_change_target(0)
	_chaos.text = CHAOS[Net.chaos]
	_level.text = LEVELS[Net.bot_level]
	refresh_players()


func refresh_players() -> void:
	_bench.queue_redraw()
	if Net.players.has(Net.my_id()):
		_look.show_look(Net.players[Net.my_id()]["hat"], Net.players[Net.my_id()]["color"])


func _process(delta: float) -> void:
	if not visible:
		return
	_clock += delta
	_bench.queue_redraw()
	if _countdown > 0.0:
		_countdown = maxf(0.0, _countdown - delta)
		_update_subtitle()


func _update_subtitle() -> void:
	if Net.phase == Net.Phase.INTERMISSION:
		_subtitle.text = "Tu peux changer de pouvoirs. On reprend dans %d s." % ceili(_countdown)
	elif Net.is_host():
		var ips := Discovery.local_addresses()
		_subtitle.text = "Les autres te voient dans leur menu. Sinon ton adresse est %s" % " ou ".join(ips.slice(0, 2))
	else:
		_subtitle.text = "On attend que l'hôte lance."


func _change_target(by: int) -> void:
	Net.target_score = clampi(Net.target_score + by, 1, 20)
	_target.text = "%d manche%s pour gagner" % [Net.target_score, "s" if Net.target_score > 1 else ""]


func _cycle_chaos() -> void:
	Net.chaos = (Net.chaos + 1) % CHAOS.size()
	_chaos.text = CHAOS[Net.chaos]


func _cycle_level() -> void:
	Net.bot_level = (Net.bot_level + 1) % LEVELS.size()
	_level.text = LEVELS[Net.bot_level]


func _on_start() -> void:
	if Net.phase == Net.Phase.LOBBY:
		Net.start_match()
	else:
		Net.skip_intermission()


func _name_of(id: int) -> String:
	return Net.players[id]["name"] if Net.players.has(id) else "Un joueur parti"


## Tout le monde attend sur la même plateforme, le meilleur à gauche.
func _draw_bench() -> void:
	var ids := Net.players.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return Net.players[a]["score"] > Net.players[b]["score"])
	var w := _bench.size.x
	var y := _bench.size.y - 84.0
	Ink.shape(_bench, PackedVector2Array([Vector2(-40, y - 4), Vector2(w * 0.4, y + 3), Vector2(w + 40, y - 3), Vector2(w + 40, y + 200), Vector2(-40, y + 200)]), Color("6a4a3a"), 7.0)
	var font := get_theme_default_font()
	var step := minf(190.0, (w - 120.0) / maxf(1.0, ids.size()))
	var champion: int = Net.phase_info.get("champion", 0)
	for i in ids.size():
		var id: int = ids[i]
		var p: Dictionary = Net.players[id]
		var r := 40.0 + 5.0 * sin(id * 2.7)
		var happy: bool = id == champion or Net.phase == Net.Phase.INTERMISSION and id == Net.phase_info.get("winner", 0)
		var hop := absf(sin(_clock * 5.0)) * 26.0 if happy else 0.0
		var c := Vector2(60.0 + step * (i + 0.5), y - r * 0.98 - hop)
		Look.draw_slime(_bench, c, r, Net.COLORS[p["color"]], p["hat"], _clock + id * 1.3, Vector2.ZERO, 3 if happy else 0)
		_bench.draw_string(font, Vector2(c.x - step / 2, y + 40), p["name"], HORIZONTAL_ALIGNMENT_CENTER, step, 28, Color("f0c04a") if id == Net.my_id() else Ink.PAPER)
		if p["score"] > 0:
			Ink.tally(_bench, Vector2(c.x - p["score"] * 3.6, y + 52), p["score"], Ink.PAPER, 20)
