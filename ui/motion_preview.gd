extends Control
## Morceau de terrain et slime, pour juger les réglages de mouvement hors partie.

const Boil = preload("res://game/boil.gd")
const Look = preload("res://ui/look_picker.gd")
const Maps = preload("res://game/maps.gd")
const PlatformView = preload("res://game/platform_view.gd")

var _boil := Boil.new()
var _ground := PlatformView.new()
var _slime := Node2D.new()
var _clock := 0.0


func _init() -> void:
	custom_minimum_size = Vector2(700, 0)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_ground.setup(1, {"half": 210.0, "tall": 0.0, "radius": 52.0, "angle": 0.0}, Maps.THEMES["prairie"])
	_ground.material = _boil.ground
	add_child(_ground)
	_slime.material = _boil.actors
	_slime.draw.connect(func() -> void: Look.draw_slime(_slime, Vector2.ZERO, 62.0, Net.COLORS[Net.my_color if Net.my_color >= 0 else 0], Net.my_hat, _clock))
	add_child(_slime)


func _process(delta: float) -> void:
	if not is_visible_in_tree():
		return
	_clock += delta
	_boil.tick(delta)
	var c := Vector2(370, 640)
	_ground.update({"half": 210.0, "tall": 0.0, "radius": 52.0, "angle": 0.0, "flags": 0}, c, delta)
	_slime.position = c - Vector2(0, 112)
	_slime.queue_redraw()
