extends Node
## Bruitages synthétisés au démarrage (aucun fichier audio à fournir).

const RATE := 22050

var _sounds := {}
var _voices: Array[AudioStreamPlayer] = []
var _next := 0


func _ready() -> void:
	# nom : fréquence de départ, d'arrivée, durée, part de bruit, volume
	_sounds = {
		"jump": _make(260, 520, 0.12, 0.0, 0.25),
		"shoot": _make(700, 240, 0.14, 0.15, 0.3),
		"dash": _make(180, 700, 0.18, 0.5, 0.35),
		"rock": _make(200, 70, 0.25, 0.3, 0.5),
		"thud": _make(110, 45, 0.18, 0.4, 0.6),
		"blink": _make(900, 1500, 0.16, 0.0, 0.25),
		"resize": _make(300, 900, 0.22, 0.0, 0.3),
		"place": _make(420, 560, 0.12, 0.0, 0.3),
		"gust": _make(500, 120, 0.35, 0.85, 0.4),
		"hit": _make(320, 140, 0.07, 0.4, 0.35),
		"explosion": _make(130, 35, 0.55, 0.75, 0.75),
		"death": _make(620, 90, 0.4, 0.15, 0.45),
		"revive": _make(400, 1200, 0.45, 0.0, 0.35),
		"splash": _make(400, 180, 0.35, 0.9, 0.4),
		"flood": _make(330, 300, 0.9, 0.05, 0.4),
	}
	for i in 14:
		var v := AudioStreamPlayer.new()
		add_child(v)
		_voices.append(v)


func play(sound: String) -> void:
	if not _sounds.has(sound):
		return
	var v := _voices[_next]
	_next = (_next + 1) % _voices.size()
	v.stream = _sounds[sound]
	v.pitch_scale = randf_range(0.92, 1.08)
	v.play()


func _make(from: float, to: float, length: float, noise: float, volume: float) -> AudioStreamWAV:
	var count := int(length * RATE)
	var data := PackedByteArray()
	data.resize(count * 2)
	var phase := 0.0
	var smooth := 0.0
	for i in count:
		var t := float(i) / count
		phase += lerpf(from, to, t) / RATE
		smooth = lerpf(smooth, randf_range(-1.0, 1.0), 0.35)
		var tone := sin(phase * TAU) + 0.3 * sin(phase * 2.0 * TAU)
		var envelope := minf(1.0, i / 80.0) * pow(1.0 - t, 1.6)
		var value := lerpf(tone, smooth * 2.0, noise) * envelope * volume
		data.encode_s16(i * 2, int(clampf(value, -1.0, 1.0) * 32000))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	return wav
