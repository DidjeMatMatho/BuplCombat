extends CanvasLayer
## Effets plein écran : tremblement du trait, arrêt du temps, nuit noire, flash.

const CODE := "
shader_type canvas_item;
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform float frozen = 0.0;
uniform float night = 0.0;
uniform float flash = 0.0;
uniform float wobble = 1.0;
uniform vec2 lights[16];
uniform int light_count = 0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y) - 0.5;
}
void fragment() {
	// Le trait bouge un peu, six poses par seconde, comme un dessin repris à la main.
	vec2 px = UV * vec2(1920.0, 1080.0);
	float pose = mod(floor(TIME * 6.0), 4.0) * 17.3;
	vec2 shake = vec2(noise(px / 21.0 + pose), noise(px / 21.0 + pose + 53.0));
	vec3 c = texture(screen, SCREEN_UV + shake * wobble * vec2(5.2 / 1920.0, 5.2 / 1080.0)).rgb;
	float grey = dot(c, vec3(0.3, 0.59, 0.11));
	c = mix(c, mix(vec3(0.165, 0.137, 0.149), vec3(0.93, 0.89, 0.79), smoothstep(0.12, 0.78, grey)), frozen);
	if (night > 0.0) {
		float lit = 0.0;
		for (int i = 0; i < light_count; i++) {
			vec2 d = (UV - lights[i]) * vec2(1.7778, 1.0);
			lit = max(lit, step(length(d) + shake.x * 0.012, 0.165));
		}
		c = mix(c, mix(vec3(0.085, 0.07, 0.09), c, lit), night);
	}
	COLOR = vec4(mix(c, vec3(0.97, 0.94, 0.88), flash * 0.4), 1.0);
}
"

var _rect: ColorRect
var _mat: ShaderMaterial
var _frozen := 0.0
var _night := 0.0


func _ready() -> void:
	layer = 1
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var shader := Shader.new()
	shader.code = CODE
	_mat = ShaderMaterial.new()
	_mat.shader = shader
	_rect.material = _mat
	add_child(_rect)


func update(delta: float, frozen: bool, night: bool, lights: Array[Vector2], flash: float) -> void:
	_frozen = move_toward(_frozen, 1.0 if frozen else 0.0, delta * 2.5)
	_night = move_toward(_night, 1.0 if night else 0.0, delta * 1.2)
	if not Settings.get_value("flashes"):
		flash = 0.0
	var wobble := 1.0 if Settings.quality() > 0 else 0.0
	# Rien à faire : on évite de recopier l'écran pour rien.
	_rect.visible = _frozen + _night + flash + wobble > 0.0
	if not _rect.visible:
		return
	var uvs := PackedVector2Array()
	for l in lights.slice(0, 16):
		uvs.append(l / Vector2(1920, 1080))
	uvs.resize(16)
	_mat.set_shader_parameter("frozen", _frozen)
	_mat.set_shader_parameter("night", _night)
	_mat.set_shader_parameter("flash", flash)
	_mat.set_shader_parameter("wobble", wobble)
	_mat.set_shader_parameter("lights", uvs)
	_mat.set_shader_parameter("light_count", mini(lights.size(), 16))
