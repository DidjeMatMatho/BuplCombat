extends CanvasLayer
## Affichage tête haute : scores, pouvoirs, journal des éliminations, annonces.

const Abilities = preload("res://game/abilities.gd")
const Hats = preload("res://ui/hats.gd")
const Icons = preload("res://ui/icons.gd")
const Ink = preload("res://ui/ink.gd")
const Maps = preload("res://game/maps.gd")
const Sim = preload("res://game/sim.gd")
const Snapshot = preload("res://game/snapshot.gd")
const Style = preload("res://ui/style.gd")
const SIZE := Vector2(1920, 1080)

var view: Node2D
var _paint: Node2D
var _font: Font
var _clock := 0.0
var _feed: Array[Dictionary] = []
var _news := ""
var _news_t := 0.0
var _ready_t: Array[float] = [0.0, 0.0, 0.0]
var _was_ready: Array[bool] = [true, true, true]
var _last_count := 0
var _wait := 0.0


func _ready() -> void:
	layer = 2
	_font = ThemeDB.fallback_font
	_paint = Node2D.new()
	_paint.draw.connect(_draw_all)
	add_child(_paint)


func reset() -> void:
	_feed.clear()
	_news_t = 0.0
	_last_count = 0
	_was_ready.fill(true)


func announce(text: String) -> void:
	_news = text
	_news_t = 2.4


func add_kill(victim: int, killer: int, cause: int) -> void:
	_feed.append({"victim": victim, "killer": killer, "cause": cause, "life": 5.0})
	if _feed.size() > 6:
		_feed.pop_front()


func _process(delta: float) -> void:
	_clock += delta
	_news_t = maxf(0.0, _news_t - delta)
	for f in _feed:
		f["life"] -= delta
	_feed = _feed.filter(func(f: Dictionary) -> bool: return f["life"] > 0.0)
	for i in 3:
		_ready_t[i] = maxf(0.0, _ready_t[i] - delta * 2.5)
	_wait -= delta
	if _wait <= 0.0:
		_wait = 0.024
		_paint.queue_redraw()


func _draw_all() -> void:
	if Settings.get_value("show_fps"):
		var line := "%d i/s" % Engine.get_frames_per_second()
		if Net.ping() >= 0:
			line += "   %d ms" % Net.ping()
		_text(line, Vector2(SIZE.x - 20, 1062), 24, Ink.PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	var state: Dictionary = view.state()
	if state.is_empty() or Net.phase != Net.Phase.PLAYING:
		return
	_draw_outside(state)
	_draw_scores(state)
	_draw_clock(state)
	if Settings.get_value("kill_feed"):
		_draw_feed()
	_draw_intro(state)
	_draw_abilities(state)
	if state["freeze"] > 0.0:
		_big("%d" % ceili(state["freeze"]), Vector2(SIZE.x / 2, 230), 120, Ink.PAPER)
	if _news_t > 0.0:
		_big(_news, Vector2(SIZE.x / 2, 250), 84, Ink.PAPER)
	if Input.is_action_pressed("scores"):
		_draw_table()


# --- Haut de l'écran ---------------------------------------------------------

func _draw_scores(state: Dictionary) -> void:
	var alive := {}
	for p: Dictionary in state["players"]:
		if p["flags"] & Snapshot.ALIVE:
			alive[p["owner"]] = true
	var ids := Net.players.keys()
	if Net.team_count:
		ids.sort_custom(func(a: int, b: int) -> bool: return Net.team_of(a) < Net.team_of(b))
	var step := minf(150.0, (SIZE.x - 260.0) / maxf(1.0, ids.size()))
	if Net.team_count:
		# Coéquipiers serrés, un seul score par équipe.
		step = minf(62.0, (SIZE.x - 260.0 - 110.0 * Net.team_count) / maxf(1.0, ids.size()))
	var x := 46.0
	for i in ids.size():
		var id: int = ids[i]
		var p: Dictionary = Net.players[id]
		var up: bool = alive.get(id, false)
		var c := Vector2(x, 44 if up else 50)
		var r := 21.0 if up else 16.0
		var color := Net.color_of(id)
		Ink.shape(_paint, Ink.blot(c, r, p["color"], 14), color if up else color.lerp(Color("8d8478"), 0.6), 3.0)
		Ink.face(_paint, p["color"], c, r, Vector2.UP, Vector2.ZERO, 0 if up else 4, false)
		if id == Net.my_id():
			Ink.stroke(_paint, Vector2(x - 24, 78), Vector2(x + 24, 75), 7.0, Ink.PAPER)
		# Les manches gagnées se comptent en bâtons, comme sur un coin de nappe.
		var last_of_side: bool = Net.team_count == 0 or i == ids.size() - 1 or Net.team_of(ids[i + 1]) != Net.team_of(id)
		if last_of_side:
			for pass_: Array in [[Vector2(2, 2), Ink.INK], [Vector2.ZERO, Ink.PAPER]]:
				Ink.tally(_paint, Vector2(x + 31, 32) + pass_[0], p["score"], pass_[1])
		x += step + (110.0 if Net.team_count and last_of_side else 0.0)


func _draw_clock(state: Dictionary) -> void:
	var flood := Sim.START_DELAY + 3.0 if state["mod"] == Sim.Mod.TIDE else Sim.SUDDEN_DEATH
	var left := ceili(maxf(0.0, flood - state["time"]))
	var at := Vector2(SIZE.x - 40, 84)
	if left > 0:
		var urgent := left <= 10
		_big(str(left), at, 92 if urgent else 68, Color("f0c04a") if urgent else Ink.PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
	var mod: int = state["mod"]
	if mod and state["time"] > Sim.START_DELAY:
		_text(Sim.MODS[mod]["name"], Vector2(SIZE.x - 40, 122), 28, Ink.PAPER, HORIZONTAL_ALIGNMENT_RIGHT)


func _draw_feed() -> void:
	var y := 176.0
	for f in _feed:
		var x := SIZE.x - 60.0
		_head(f["victim"], Vector2(x, y), 4)
		x -= 48.0
		var c := Vector2(x, y)
		_paint.draw_colored_polygon(Ink.blot(c, 20, f["cause"], 12), Ink.PAPER)
		if f["cause"] >= 0:
			Icons.draw(_paint, f["cause"], c, 14)
		else:
			_draw_cause(f["cause"], c)
		if f["killer"] != 0 and f["killer"] != f["victim"]:
			_head(f["killer"], Vector2(x - 48.0, y), 3)
		y += 52.0


## Mort sans pouvoir : goutte d'eau, étau, bouche ou flèche vers la sortie.
func _draw_cause(cause: int, c: Vector2) -> void:
	match cause:
		Sim.SQUASHED:
			for side: float in [-1.0, 1.0]:
				_paint.draw_line(c + Vector2(-13, side * 11), c + Vector2(13, side * 11), Ink.INK, 7.0)
				_paint.draw_line(c + Vector2(0, side * 7), c + Vector2(0, side * 2), Icons.HIT, 4.0)
		Sim.EATEN:
			_paint.draw_circle(c, 13.0, Icons.HIT, true, -1.0, true)
			_paint.draw_colored_polygon([c + Vector2(-2, 0), c + Vector2(16, -9), c + Vector2(16, 9)], Ink.PAPER)
			_paint.draw_circle(c + Vector2(0, -7), 2.5, Ink.INK, true, -1.0, true)
		Sim.LOST:
			_paint.draw_line(c + Vector2(-13, 0), c + Vector2(7, 0), Ink.INK, 5.0, true)
			_paint.draw_polyline([c + Vector2(0, -9), c + Vector2(9, 0), c + Vector2(0, 9)], Ink.INK, 5.0, true)
			_paint.draw_line(c + Vector2(14, -13), c + Vector2(14, 13), Icons.HIT, 4.0)
		_:
			_paint.draw_colored_polygon([c + Vector2(1, -14), c + Vector2(9, 2), c + Vector2(6, 11), c + Vector2(-6, 11), c + Vector2(-9, 3)], Color("2f79a3"))


func _head(id: int, c: Vector2, mood: int) -> void:
	var kind: int = Net.players[id]["color"] if Net.players.has(id) else 0
	Ink.shape(_paint, Ink.blot(c, 19, kind, 14), view.color_of(id), 3.0)
	Ink.face(_paint, kind, c, 19, Vector2.UP, Vector2.ZERO, mood, false)


# --- Hors de l'écran ---------------------------------------------------------

## Une pastille au bord montre qui est sorti. Son liseré se referme jusqu'à la limite.
func _draw_outside(state: Dictionary) -> void:
	for p: Dictionary in state["players"]:
		var mine: bool = p["owner"] == Net.my_id()
		var flags: int = p["flags"]
		if not flags & Snapshot.ALIVE or flags & (Snapshot.GONE | Snapshot.HIDDEN) or (flags & Snapshot.INVISIBLE and not mine):
			continue
		var pos: Vector2 = view.shown_position(p)
		var r: float = Sim.PLAYER_RADIUS * p["scale"]
		if pos.x > -r and pos.x < SIZE.x + r and pos.y > -r:
			continue
		var at := pos.clamp(Vector2(64, 150), SIZE - Vector2(64, 170))
		var way := (pos - at).normalized()
		var danger := clampf(maxf(maxf(-pos.x, pos.x - SIZE.x) / Sim.OUT_SIDE, -pos.y / Sim.OUT_TOP), 0.0, 1.0)
		var side := way.orthogonal()
		var hot := danger > 0.6 and fmod(_clock, 0.24) < 0.12
		Ink.shape(_paint, PackedVector2Array([at + way * 56.0, at + side * 20.0 + way * 28.0, at - side * 20.0 + way * 28.0]), Ink.PAPER, 3.0)
		Ink.shape(_paint, Ink.blot(at, 36.0, p["owner"], 18), Color("eba08f") if hot else Ink.PAPER, 4.0)
		_head(p["owner"], at, 2)
		_paint.draw_arc(at, 31.0, -PI / 2, -PI / 2 + TAU * danger, 32, Style.ACCENT, 6.0, true)


# --- Début de manche ---------------------------------------------------------

func _draw_intro(state: Dictionary) -> void:
	var time: float = state["time"]
	var mid := SIZE / 2
	if time < Sim.START_DELAY:
		var left := Sim.START_DELAY - time
		var count := ceili(left)
		if count != _last_count:
			_last_count = count
			view.sfx.play("count", mid)
		_big(Maps.LIST[state["map"]]["name"], Vector2(SIZE.x - 60, 1034), 118, Ink.PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
		_text("manche %d, %d pour gagner" % [Net.phase_info.get("round", 1), Net.phase_info.get("target", 5)], Vector2(SIZE.x - 40, 126), 34, Ink.PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
		if Net.team_of(Net.my_id()) >= 0:
			_text("Tu joues avec %s" % Net.TEAMS[Net.team_of(Net.my_id())]["name"], Vector2(SIZE.x - 40, 168), 34, Ink.PAPER, HORIZONTAL_ALIGNMENT_RIGHT)
		var mod: int = state["mod"]
		if mod:
			_plate(Rect2(SIZE.x / 2 - 330, 120, 660, 124), Icons.HIT, 5.0)
			_big(Sim.MODS[mod]["name"], Vector2(SIZE.x / 2, 184), 62, Ink.PAPER, HORIZONTAL_ALIGNMENT_CENTER, false)
			_text(Sim.MODS[mod]["desc"], Vector2(SIZE.x / 2, 226), 34, Ink.PAPER, HORIZONTAL_ALIGNMENT_CENTER, 1400.0, false)
		_big(str(count), Vector2(mid.x, 600), 260, Ink.PAPER)
	elif time < Sim.START_DELAY + 0.8:
		if _last_count != -1:
			_last_count = -1
			view.sfx.play("go", mid)
		_big("Allez !", Vector2(mid.x, 600), 200, Ink.PAPER)


# --- Pouvoirs ----------------------------------------------------------------

func _draw_abilities(state: Dictionary) -> void:
	var me := {}
	for p: Dictionary in state["players"]:
		if p["id"] == Net.my_id():
			me = p
	if me.is_empty():
		_text("Tu entres à la prochaine manche", Vector2(SIZE.x / 2, SIZE.y - 40), 34, Ink.PAPER)
		return
	if not me["flags"] & Snapshot.ALIVE:
		_text("Perdu. Tu rejoues à la prochaine manche.", Vector2(SIZE.x / 2, SIZE.y - 34), 34, Ink.PAPER)
		return
	var big: float = Settings.get_value("hud_scale")
	var grounded: bool = me["flags"] & Snapshot.GROUNDED != 0
	for i in Abilities.SLOTS:
		var ability: int = me["abilities"][i]
		var left: float = me["cooldowns"][i]
		var using: bool = me["act"] == ability and me["slot"] == i
		var spent: bool = me["cooldowns"][i] == Snapshot.SPENT
		if using:
			left = 0.0
		var usable := left <= 0.0
		if usable and not _was_ready[i]:
			_ready_t[i] = 1.0
			view.sfx.play("ready", SIZE / 2)
		_was_ready[i] = usable or using
		var pop := 1.0 + 0.14 * _ready_t[i]
		var lift := -10.0 if using else 0.0
		_paint.draw_set_transform(Vector2(84.0 + i * 126.0, SIZE.y / big - 88.0 + lift) * big, [-0.03, 0.02, -0.015][i], Vector2.ONE * big * pop)
		var blocked := usable and Abilities.needs_ground(ability) and not grounded and not using
		var dull := blocked or not usable
		_plate(Rect2(-50, -50, 100, 100), Color("b9ae98") if dull else Ink.PAPER, 1.0 if dull else 6.0)
		Icons.draw(_paint, ability, Vector2(0, -2), 33, 0.4 if dull else 1.0)
		if spent:
			for pass_: Array in [[Vector2(2, 3), Ink.INK, 13.0], [Vector2.ZERO, Icons.HIT, 9.0]]:
				Ink.stroke(_paint, Vector2(-40, 36) + pass_[0], Vector2(40, -34) + pass_[0], pass_[2], pass_[1])
		elif left > 0.0:
			# Le papier reprend sa couleur de bas en haut.
			_paint.draw_rect(Rect2(-46, 46 - 92.0 * (1.0 - left), 92, 92.0 * (1.0 - left)), Color(Ink.PAPER, 0.75))
			var seconds := left * float(Abilities.LIST[ability]["cd"])
			_big(str(ceili(seconds)), Vector2(0, 20), 56, Ink.PAPER)
		_text(Settings.bind_name("ability_%d" % i, view.using_pad), Vector2(0, 76), 26, Ink.PAPER)
		if state["time"] < Sim.START_DELAY + 2.0:
			# Les noms longs rétrécissent pour ne pas toucher le voisin.
			var title: String = Abilities.LIST[ability]["name"]
			var wide := _font.get_string_size(title, HORIZONTAL_ALIGNMENT_LEFT, -1, 28).x
			_text(title, Vector2(0, -64), int(28.0 * minf(1.0, 108.0 / wide)), Ink.PAPER)
	_paint.draw_set_transform(Vector2.ZERO)


# --- Tableau (touche maintenue) ----------------------------------------------

func _draw_table() -> void:
	var ids := Net.players.keys()
	ids.sort_custom(func(a: int, b: int) -> bool: return Net.players[a]["score"] > Net.players[b]["score"])
	var h := 84.0 + ids.size() * 54.0
	var top := SIZE.y / 2 - h / 2
	_plate(Rect2(480, top, 960, h), Style.PANEL, 8.0)
	_text("éliminations", Vector2(1180, top + 46), 26, Ink.INK, HORIZONTAL_ALIGNMENT_CENTER, 200, false)
	_text("morts", Vector2(1340, top + 46), 26, Ink.INK, HORIZONTAL_ALIGNMENT_CENTER, 200, false)
	var y := top + 92.0
	for id: int in ids:
		var p: Dictionary = Net.players[id]
		_head(id, Vector2(532, y - 10), 0)
		_text(p["name"], Vector2(570, y), 34, Style.ACCENT if id == Net.my_id() else Ink.INK, HORIZONTAL_ALIGNMENT_LEFT, 280, false)
		Ink.tally(_paint, Vector2(860, y - 24), p["score"], Ink.INK, 26)
		_text(str(p["kills"]), Vector2(1180, y), 34, Ink.INK, HORIZONTAL_ALIGNMENT_CENTER, 200, false)
		_text(str(p["deaths"]), Vector2(1340, y), 34, Ink.INK, HORIZONTAL_ALIGNMENT_CENTER, 200, false)
		y += 54.0


# --- Outils ------------------------------------------------------------------

## Morceau de papier découpé, avec sa tranche d'encre.
func _plate(rect: Rect2, color: Color, drop: float) -> void:
	var a := rect.position
	var b := rect.end
	var pts := PackedVector2Array([a + Vector2(2, 3), Vector2(b.x - 3, a.y - 1), b + Vector2(2, -3), Vector2(a.x - 2, b.y + 2)])
	var under := pts.duplicate()
	for i in under.size():
		under[i] += Vector2(drop * 0.5, drop)
	_paint.draw_colored_polygon(under, Ink.INK)
	Ink.shape(_paint, pts, color, 3.0)


func _big(text: String, at: Vector2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER, outline := true) -> void:
	_write(Style.BOLD, text, at, size, color, align, 1700.0, maxi(12, size / 7) if outline else 0)


func _text(text: String, at: Vector2, size: int, color: Color, align := HORIZONTAL_ALIGNMENT_CENTER, width := 1400.0, outline := true) -> void:
	_write(_font, text, at, size, color, align, width, 9 if outline else 0)


func _write(font: Font, text: String, at: Vector2, size: int, color: Color, align: HorizontalAlignment, width: float, outline: int) -> void:
	var start := at
	if align == HORIZONTAL_ALIGNMENT_CENTER:
		start.x -= width / 2
	elif align == HORIZONTAL_ALIGNMENT_RIGHT:
		start.x -= width
	if outline:
		_paint.draw_string_outline(font, start, text, align, width, size, outline, Ink.INK)
	_paint.draw_string(font, start, text, align, width, size, color)
