extends ColorRect
## Eau (ou lave) au premier plan : un aplat, un trait d'encre, quelques reflets.

const LEFT := -200.0
const SPAN := Vector2(2320, 1400)
const MARGIN := 40.0            ## Place laissée aux vagues au-dessus du niveau.

const CODE := "
shader_type canvas_item;
uniform vec4 base : source_color;
uniform float beat = 0.0;
float wave(float x, float t) {
	// Vagues pointues, comme découpées aux ciseaux.
	float a = abs(fract(x / 118.0 + t * 0.10) - 0.5) * 2.0;
	return a * a * 15.0 + sin(x * 0.006 + t * 0.6) * 5.0;
}
void fragment() {
	float t = beat;
	vec2 p = UV * vec2(2320.0, 1400.0) - vec2(200.0, 40.0);
	float d = p.y - wave(p.x, t);
	float ink = step(0.0, d) * step(d, 6.0);
	vec3 c = base.rgb;
	// Quelques traits plus clairs, disposés en quinconce.
	vec2 cell = vec2(p.x / 210.0 + t * 0.03, p.y / 34.0);
	float row = floor(cell.y);
	cell.x += fract(sin(row * 91.7) * 437.5);
	float pick = fract(sin(floor(cell.x) * 12.9 + row * 78.2) * 4375.5);
	vec2 q = fract(cell) - vec2(0.5);
	float mark = step(abs(q.x), 0.10 + pick * 0.14) * step(abs(q.y + q.x * 0.15), 0.07) * step(0.45, pick) * step(26.0, d);
	c = mix(c, base.rgb * 1.28 + 0.03, mark);
	c = mix(c, vec3(0.165, 0.137, 0.149), ink);
	COLOR = vec4(c, step(0.0, d) * 0.94);
}
"


var _phase := 0.0
var _wait := 0.0


func _init() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	size = SPAN
	var shader := Shader.new()
	shader.code = CODE
	var mat := ShaderMaterial.new()
	mat.shader = shader
	material = mat


func update(level: float, palette: Dictionary, delta: float) -> void:
	position = Vector2(LEFT, level - MARGIN)
	var mat := material as ShaderMaterial
	mat.set_shader_parameter("base", palette["water"])
	# L'animation avance par à-coups, huit poses par seconde.
	_phase += delta * float(Settings.get_value("water_motion"))
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.125
		mat.set_shader_parameter("beat", _phase)
