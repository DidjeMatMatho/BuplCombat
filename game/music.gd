extends Node
## Musique composée et synthétisée au démarrage, dans un fil séparé.
## Deux boucles : une calme pour les menus, une nerveuse pour la baston.

const Sfx = preload("res://game/sfx.gd")
const RATE := 22050

## Accords en demi-tons depuis le la grave (110 Hz), un par mesure.
const CALM := {
	"bpm": 92.0, "chords": [[3, 7, 10, 14], [0, 3, 7, 10], [8, 12, 15, 19], [10, 14, 17, 20]],
	"lead": [[0, 22], [3, 19], [6, 15], [10, 17], [14, 19], [16, 24], [19, 22], [22, 19], [26, 15], [32, 20], [35, 24], [38, 27], [42, 24],
		[46, 22], [48, 26], [51, 22], [54, 20], [58, 17]],
}
const FIGHT := {
	"bpm": 144.0, "chords": [[0, 3, 7, 12], [0, 3, 7, 12], [8, 12, 15, 20], [10, 14, 17, 22], [0, 3, 7, 12], [3, 7, 10, 15], [8, 12, 15, 20], [7, 11, 14, 19]],
	"lead": [[0, 24], [3, 27], [6, 31], [8, 29], [10, 27], [12, 24], [16, 24], [19, 27], [22, 31], [24, 34], [28, 31],
		[32, 32], [35, 31], [38, 27], [42, 24], [48, 26], [51, 29], [54, 34], [56, 33], [60, 29],
		[64, 36], [66, 34], [68, 31], [72, 27], [76, 31], [80, 34], [83, 31], [86, 27], [90, 31],
		[96, 32], [99, 36], [102, 39], [106, 36], [112, 35], [115, 31], [118, 35], [120, 38], [124, 35]],
}

var _players := {}
var _task := -1
var _current := ""
var _built := {}


func _ready() -> void:
	for track: String in ["calme", "baston"]:
		var p := AudioStreamPlayer.new()
		p.bus = "Musique"
		p.volume_db = -60.0
		add_child(p)
		_players[track] = p
	if DisplayServer.get_name() == "headless":
		return
	_task = WorkerThreadPool.add_task(_compose)


func _exit_tree() -> void:
	if _task >= 0:
		WorkerThreadPool.wait_for_task_completion(_task)


func play(track: String, pitch := 1.0) -> void:
	for t: String in _players:
		_players[t].pitch_scale = pitch
	if track == _current:
		return
	_current = track
	_fade()


func _fade() -> void:
	for t: String in _players:
		var p: AudioStreamPlayer = _players[t]
		if p.stream == null:
			continue
		var on := t == _current
		if on and not p.playing:
			p.play()
		var tween := create_tween()
		tween.tween_property(p, "volume_db", -7.0 if on else -60.0, 0.7 if on else 1.2)
		if not on:
			tween.tween_callback(func() -> void:
				if t != _current:
					p.stop())


func _compose() -> void:
	var calm := _render(CALM, false)
	_deliver.call_deferred("calme", calm)
	var fight := _render(FIGHT, true)
	_deliver.call_deferred("baston", fight)


func _deliver(track: String, wav: AudioStreamWAV) -> void:
	_players[track].stream = wav
	if track == _current:
		_fade()


func _render(song: Dictionary, fight: bool) -> AudioStreamWAV:
	var step := 60.0 / float(song["bpm"]) / 4.0     # Une double-croche.
	var chords: Array = song["chords"]
	var steps := chords.size() * 16
	var out := PackedFloat32Array()
	out.resize(int(steps * step * RATE))
	for bar in chords.size():
		var chord: Array = chords[bar]
		var at := bar * 16
		if fight:
			for i in 16:
				if i % 4 != 0:
					_note(out, (at + i) * step, step * 1.1, chord[0] - 12 + (12 if i % 8 == 6 else 0), 0.2, 1)
				_note(out, (at + i) * step, step * 0.8, chord[[0, 1, 2, 3, 2, 1, 3, 2][i % 8]] + 12, 0.055, 1)
				_drum(out, (at + i) * step, 2, 0.05 if i % 2 else 0.09)
			for i: int in [0, 4, 8, 12]:
				_drum(out, (at + i) * step, 0, 0.5)
			for i: int in [4, 12] + ([14, 15] if bar % 4 == 3 else []):
				_drum(out, (at + i) * step, 1, 0.26)
		else:
			_note(out, at * step, step * 7, chord[0] - 12, 0.22, 2)
			_note(out, (at + 8) * step, step * 6, chord[2] - 12, 0.18, 2)
			for i in 8:
				_note(out, (at + i * 2) * step, step * 4, chord[[0, 2, 3, 1, 2, 3, 1, 2][i]] + 12, 0.07, 0)
			for i: int in [0, 10]:
				_drum(out, (at + i) * step, 0, 0.24)
			for i: int in [4, 12]:
				_drum(out, (at + i) * step, 2, 0.12)
	var lead: Array = song["lead"]
	for i in lead.size():
		var next: float = lead[i + 1][0] if i + 1 < lead.size() else steps
		_note(out, lead[i][0] * step, minf(next - lead[i][0], 6.0) * step, lead[i][1], 0.1 if fight else 0.12, 1 if fight else 0)
		# Écho discret.
		_note(out, (lead[i][0] + 3) * step, step * 2, lead[i][1], 0.03, 0)
	var wav: AudioStreamWAV = Sfx._wav(out)
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = out.size()
	return wav


## wave : 0 clochette, 1 carrée douce, 2 basse ronde. Déborde sur le début : boucle parfaite.
func _note(out: PackedFloat32Array, at: float, length: float, semitone: int, volume: float, wave: int) -> void:
	var f := 110.0 * pow(2.0, semitone / 12.0) * TAU / RATE
	var start := int(at * RATE)
	var count := int(length * RATE)
	var size := out.size()
	for i in count:
		var t := float(i) / count
		var x := i * f
		var v := sin(x)
		if wave == 1:
			v = clampf(v * 2.6, -1.0, 1.0) * 0.7
		elif wave == 0:
			v += 0.35 * sin(x * 2.0) * (1.0 - t)
		out[(start + i) % size] += v * volume * minf(1.0, i / 110.0) * (1.0 - t)


## kind : 0 grosse caisse, 1 caisse claire, 2 charleston.
func _drum(out: PackedFloat32Array, at: float, kind: int, volume: float) -> void:
	var start := int(at * RATE)
	var count := int([0.2, 0.15, 0.04][kind] * RATE)
	var size := out.size()
	var phase := 0.0
	var last := 0.0
	for i in count:
		var t := float(i) / count
		var v := 0.0
		if kind == 0:
			phase += lerpf(140.0, 42.0, sqrt(t)) * TAU / RATE
			v = sin(phase)
		else:
			var noise := randf_range(-1.0, 1.0)
			v = noise - last if kind == 2 else noise * 0.8 + sin(i * 0.055) * 0.5
			last = noise
		out[(start + i) % size] += v * volume * (1.0 - t) * (1.0 - t)
