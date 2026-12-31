extends Node2D
## Bruitages synthétisés au démarrage (aucun fichier audio à fournir).
## Les sons viennent de l'endroit où ils se produisent, à gauche ou à droite.

const RATE := 22050
const VOICES := 24

## nom : couches [onde, fréquence de départ, d'arrivée, durée, volume, retard].
## Ondes : s sinus, c carrée douce, t triangle, n bruit filtré (fréquence = éclat).
const RECIPES := {
	"jump": [["s", 240, 560, 0.13, 0.3], ["n", 900, 300, 0.05, 0.08]],
	"land": [["s", 150, 70, 0.09, 0.3], ["n", 700, 200, 0.07, 0.15]],
	"shoot": [["c", 760, 220, 0.12, 0.16], ["n", 4000, 800, 0.08, 0.2]],
	"shoot_heavy": [["s", 210, 70, 0.24, 0.45], ["n", 1200, 200, 0.2, 0.25]],
	"launch": [["n", 600, 5000, 0.5, 0.35], ["c", 110, 260, 0.35, 0.14]],
	"ray": [["c", 1500, 420, 0.2, 0.14], ["s", 2200, 700, 0.26, 0.2]],
	"dash": [["n", 900, 6000, 0.2, 0.4], ["s", 190, 620, 0.18, 0.22]],
	"rock": [["s", 170, 60, 0.28, 0.5], ["n", 900, 200, 0.22, 0.35]],
	"thud": [["s", 120, 42, 0.22, 0.65], ["n", 600, 120, 0.12, 0.4]],
	"bounce": [["s", 330, 190, 0.07, 0.2]],
	"blink": [["s", 700, 1700, 0.16, 0.22], ["s", 1050, 2500, 0.16, 0.12, 0.05]],
	"vanish": [["t", 1300, 330, 0.3, 0.22], ["s", 660, 1320, 0.25, 0.1, 0.08]],
	"resize": [["s", 280, 880, 0.24, 0.22], ["t", 420, 1320, 0.24, 0.14]],
	"place": [["s", 420, 560, 0.08, 0.26], ["s", 620, 840, 0.1, 0.22, 0.06]],
	"grab": [["n", 1500, 500, 0.09, 0.25], ["s", 220, 330, 0.1, 0.26]],
	"split": [["s", 300, 150, 0.12, 0.3], ["s", 180, 620, 0.12, 0.3, 0.1], ["n", 700, 1800, 0.12, 0.2, 0.08]],
	"gulp": [["s", 360, 120, 0.1, 0.4], ["s", 140, 300, 0.12, 0.35, 0.1], ["n", 500, 150, 0.12, 0.25]],
	"squash": [["n", 2600, 200, 0.16, 0.6], ["s", 140, 50, 0.2, 0.6]],
	"devour": [["s", 200, 30, 0.8, 0.7], ["n", 1500, 60, 0.7, 0.5], ["t", 420, 60, 0.6, 0.18]],
	"gust": [["n", 300, 3200, 0.16, 0.45], ["n", 3200, 250, 0.4, 0.45, 0.12]],
	"shock": [["s", 160, 32, 0.6, 0.75], ["n", 2600, 120, 0.5, 0.55]],
	"rise": [["s", 180, 900, 0.45, 0.24], ["n", 500, 3000, 0.4, 0.16]],
	"dive": [["s", 1100, 180, 0.35, 0.24], ["n", 4000, 700, 0.35, 0.22]],
	"drill": [["c", 90, 170, 0.18, 0.2], ["n", 1500, 500, 0.15, 0.3]],
	"beam": [["c", 160, 640, 0.25, 0.18], ["n", 800, 6000, 0.25, 0.3]],
	"charge": [["t", 220, 440, 0.3, 0.2]],
	"spike": [["n", 5000, 900, 0.14, 0.4], ["c", 300, 900, 0.09, 0.14]],
	"stick": [["n", 2400, 300, 0.06, 0.35], ["s", 210, 120, 0.09, 0.3]],
	"hit": [["n", 1800, 400, 0.08, 0.3], ["s", 320, 140, 0.08, 0.25]],
	"crumble": [["n", 1200, 150, 0.35, 0.4]],
	"smoke": [["n", 900, 2600, 0.5, 0.35]],
	"alert": [["c", 980, 980, 0.07, 0.16], ["c", 1300, 1300, 0.12, 0.16, 0.09]],
	"merge": [["s", 90, 40, 0.6, 0.6], ["t", 500, 120, 0.5, 0.2]],
	"pop": [["s", 420, 1100, 0.07, 0.35], ["n", 3500, 900, 0.06, 0.25]],
	"fizzle": [["n", 2200, 300, 0.3, 0.25], ["s", 500, 160, 0.3, 0.16]],
	"freeze": [["t", 1400, 110, 1.1, 0.4], ["s", 90, 40, 1.2, 0.5], ["n", 5000, 200, 0.9, 0.25]],
	"unfreeze": [["t", 110, 1400, 0.6, 0.35], ["n", 300, 5000, 0.5, 0.25]],
	"explosion": [["s", 150, 30, 0.6, 0.8], ["n", 3400, 90, 0.75, 0.8], ["n", 6000, 1500, 0.1, 0.35]],
	"death": [["c", 640, 90, 0.36, 0.18], ["s", 420, 60, 0.3, 0.4], ["n", 1700, 300, 0.22, 0.35]],
	"revive": [["s", 523, 523, 0.14, 0.24], ["s", 659, 659, 0.14, 0.24, 0.1], ["s", 784, 784, 0.14, 0.24, 0.2], ["s", 1047, 1047, 0.4, 0.26, 0.3]],
	"splash": [["n", 1200, 3400, 0.12, 0.45], ["n", 2600, 300, 0.5, 0.45, 0.08], ["s", 300, 120, 0.2, 0.2]],
	"flood": [["c", 330, 330, 0.35, 0.16], ["c", 262, 262, 0.35, 0.16, 0.4], ["c", 330, 330, 0.35, 0.16, 0.8], ["c", 262, 262, 0.5, 0.16, 1.2]],
	"final": [["s", 80, 30, 1.4, 0.7], ["t", 900, 90, 1.1, 0.22]],
	"score": [["s", 880, 880, 0.08, 0.24], ["s", 1319, 1319, 0.22, 0.26, 0.07]],
	"ready": [["s", 1175, 1175, 0.05, 0.1], ["s", 1568, 1568, 0.09, 0.1, 0.05]],
	"count": [["c", 440, 440, 0.12, 0.16], ["s", 440, 440, 0.2, 0.25]],
	"go": [["c", 880, 880, 0.35, 0.16], ["s", 880, 880, 0.45, 0.3], ["s", 1319, 1319, 0.45, 0.2]],
	"click": [["s", 620, 480, 0.05, 0.22]],
	"hover": [["s", 900, 940, 0.025, 0.08]],
	"win": [["c", 523, 523, 0.14, 0.14], ["c", 659, 659, 0.14, 0.14, 0.14], ["c", 784, 784, 0.14, 0.14, 0.28], ["c", 1047, 1047, 0.6, 0.16, 0.42], ["s", 523, 523, 0.6, 0.2, 0.42]],
	"emote_0": [["s", 520, 700, 0.08, 0.25], ["s", 520, 700, 0.08, 0.25, 0.11], ["s", 520, 760, 0.12, 0.25, 0.22]],
	"emote_1": [["s", 500, 420, 0.14, 0.26], ["s", 400, 240, 0.3, 0.26, 0.17]],
	"emote_2": [["c", 300, 300, 0.09, 0.13], ["c", 300, 480, 0.2, 0.15, 0.13]],
	"emote_3": [["s", 659, 659, 0.12, 0.24], ["s", 988, 988, 0.28, 0.24, 0.12]],
}

## Boucles : fréquence, part de bruit, éclat du bruit, vibrato.
const LOOPS := {
	"beam": [220.0, 0.35, 0.7, 30.0], "engine": [70.0, 0.75, 0.25, 12.0],
	"drill": [105.0, 0.5, 0.5, 40.0], "charge": [330.0, 0.05, 0.5, 8.0],
}

var _sounds := {}
var _voices: Array[AudioStreamPlayer2D] = []
var _loops := {}
var _last := {}
var _next := 0
var _task := -1


func _ready() -> void:
	for i in VOICES:
		_voices.append(_voice())
	for loop: String in LOOPS:
		var v := _voice()
		v.position = Vector2(960, 540)
		v.volume_db = -80.0
		_loops[loop] = v
	# La synthèse prend une à deux secondes : en arrière-plan, sans figer l'écran.
	if DisplayServer.get_name() != "headless":
		_task = WorkerThreadPool.add_task(_synthesize)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


func _synthesize() -> void:
	# D'abord les sons des menus.
	var names := RECIPES.keys()
	names.sort_custom(func(a: String, b: String) -> bool: return a in ["click", "hover"] and not b in ["click", "hover"])
	for sound: String in names:
		_deliver.call_deferred(sound, _wav(_mix(RECIPES[sound])))
	for loop: String in LOOPS:
		_deliver_loop.call_deferred(loop, _make_loop(LOOPS[loop]))


func _deliver(sound: String, wav: AudioStreamWAV) -> void:
	_sounds[sound] = wav


func _deliver_loop(loop: String, wav: AudioStreamWAV) -> void:
	_loops[loop].stream = wav


func _voice() -> AudioStreamPlayer2D:
	var v := AudioStreamPlayer2D.new()
	v.bus = "Bruitages"
	v.max_distance = 100000.0
	v.attenuation = 0.0001
	v.panning_strength = 0.8
	add_child(v)
	return v


func play(sound: String, at := Vector2(960, 540)) -> void:
	if not _sounds.has(sound):
		return
	# Dix explosions dans la même image ne doivent pas saturer.
	var now := Time.get_ticks_msec()
	if now - int(_last.get(sound, -100)) < 35:
		return
	_last[sound] = now
	var v := _voices[_next]
	_next = (_next + 1) % _voices.size()
	v.stream = _sounds[sound]
	v.position = at
	v.pitch_scale = randf_range(0.93, 1.07) if sound not in ["count", "go", "win", "revive", "flood"] else 1.0
	v.play()


func set_loop(loop: String, level: float, pitch := 1.0) -> void:
	var v: AudioStreamPlayer2D = _loops.get(loop)
	if v == null or v.stream == null:
		return
	if level > 0.0:
		v.volume_db = linear_to_db(0.35 * level)
		v.pitch_scale = pitch
		if not v.playing:
			v.play()
	elif v.playing:
		v.stop()


func _mix(layers: Array) -> PackedFloat32Array:
	var length := 0.0
	for l: Array in layers:
		length = maxf(length, float(l[3]) + (float(l[5]) if l.size() > 5 else 0.0))
	var out := PackedFloat32Array()
	out.resize(int(length * RATE) + 1)
	for l: Array in layers:
		var wave: String = l[0]
		var from := float(l[1])
		var to := float(l[2])
		var volume := float(l[4])
		var start := int((float(l[5]) if l.size() > 5 else 0.0) * RATE)
		var count := int(float(l[3]) * RATE)
		var phase := 0.0
		var smooth := 0.0
		for i in count:
			var t := float(i) / count
			var f := lerpf(from, to, t)
			var v := 0.0
			if wave == "n":
				smooth += (randf_range(-1.0, 1.0) - smooth) * minf(1.0, f * TAU / RATE)
				v = smooth * 1.6
			else:
				phase = fmod(phase + f / RATE, 1.0)
				match wave:
					"s": v = sin(phase * TAU)
					"c": v = clampf(sin(phase * TAU) * 4.0, -1.0, 1.0)
					"t": v = 4.0 * absf(phase - 0.5) - 1.0
			out[start + i] += v * volume * minf(1.0, i / 60.0) * (1.0 - t) * (1.0 - t)
	return out


func _make_loop(recipe: Array) -> AudioStreamWAV:
	# Un nombre entier de périodes sur une seconde : la boucle est sans clic.
	var out := PackedFloat32Array()
	out.resize(RATE)
	var smooth := 0.0
	for i in RATE:
		var t := float(i) / RATE
		smooth += (randf_range(-1.0, 1.0) - smooth) * float(recipe[2])
		var tone := sin(t * TAU * recipe[0]) + 0.5 * sin(t * TAU * recipe[0] * 2.0) + 0.25 * sin(t * TAU * recipe[0] * 3.0)
		out[i] = lerpf(tone * 0.5, smooth, recipe[1]) * (0.8 + 0.2 * sin(t * TAU * recipe[3])) * 0.6
	var wav := _wav(out)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = RATE
	return wav


static func _wav(samples: PackedFloat32Array) -> AudioStreamWAV:
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
