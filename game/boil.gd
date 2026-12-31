extends RefCounted
## Tremblement du trait, réglable séparément pour le fond, le terrain et les slimes.
## Le trait garde toujours ses irrégularités ; le réglage dose seulement ce qui bouge.

const POSES := 4                ## Dessins différents avant de boucler.
const RATES := [2.0, 3.5, 6.0]  ## Poses par seconde : lent, moyen, rapide.
## Réglages proposés dans les options.
const PRESETS := {
	"Rien ne bouge": {"boil_bg": 0.0, "boil_ground": 0.0, "boil_actors": 0.0, "water_motion": 0.0, "decor_motion": 0.0},
	"Calme": {"boil_bg": 0.0, "boil_ground": 0.15, "boil_actors": 0.25, "water_motion": 0.5, "decor_motion": 0.6, "boil_rate": 0},
	"Très animé": {"boil_bg": 1.0, "boil_ground": 1.0, "boil_actors": 1.0, "water_motion": 1.0, "decor_motion": 1.0, "boil_rate": 2},
}

const NOISE := "
uniform float still = 0.0;
uniform float moving = 0.0;
uniform float pose = 0.0;
float hash(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float noise(vec2 p) {
	vec2 i = floor(p);
	vec2 f = smoothstep(vec2(0.0), vec2(1.0), fract(p));
	return mix(mix(hash(i), hash(i + vec2(1, 0)), f.x), mix(hash(i + vec2(0, 1)), hash(i + vec2(1, 1)), f.x), f.y) - 0.5;
}
vec2 bump(vec2 p, float seed) { return vec2(noise(p / 21.0 + seed), noise(p / 21.0 + seed + 53.0)); }
vec2 shake(vec2 p) {
	vec2 rest = bump(p, 0.0);
	return (rest * still + (bump(p, pose * 17.3) - rest) * moving) * 5.2;
}
"
## Déplace les points du dessin, dans le repère de l'objet : rien n'ondule quand il avance.
const POINTS := "shader_type canvas_item;" + NOISE + "
void vertex() { VERTEX += shake(VERTEX); }
"
## Pour les slimes et les effets. Certains morceaux (chapeaux, bulles) sont dessinés à
## leur propre échelle : le décalage est donc calculé en pixels puis ramené à la leur.
const ACTORS := "shader_type canvas_item;" + NOISE + "
void vertex() {
	mat2 turn = mat2(MODEL_MATRIX[0].xy, MODEL_MATRIX[1].xy);
	vec2 at = (MODEL_MATRIX * vec4(VERTEX, 0.0, 1.0)).xy;
	if (abs(determinant(turn)) > 0.0001) { VERTEX += inverse(turn) * shake(at); }
}
"
## Déforme ce qui est déjà peint derrière.
const SCREEN := "shader_type canvas_item;" + NOISE + "
uniform sampler2D screen : hint_screen_texture, repeat_disable, filter_linear;
uniform vec2 slide = vec2(0.0);
varying vec2 at;
void vertex() { at = VERTEX; }
void fragment() {
	COLOR = vec4(texture(screen, SCREEN_UV + shake(at - slide) / vec2(1920.0, 1080.0)).rgb, 1.0);
}
"

var ground := _material(POINTS, 1.0)
var actors := _material(ACTORS, 0.0)
var backdrop := _material(SCREEN, 1.0)
var _clock := 0.0


static func _material(code: String, still: float) -> ShaderMaterial:
	var shader := Shader.new()
	shader.code = code
	var m := ShaderMaterial.new()
	m.shader = shader
	m.set_shader_parameter("still", still)
	return m


func tick(delta: float) -> void:
	_clock += delta * RATES[Settings.get_value("boil_rate")]
	var pose := floorf(fposmod(_clock, POSES))
	for part: Array in [[backdrop, "boil_bg"], [ground, "boil_ground"], [actors, "boil_actors"]]:
		part[0].set_shader_parameter("pose", pose)
		part[0].set_shader_parameter("moving", float(Settings.get_value(part[1])))
