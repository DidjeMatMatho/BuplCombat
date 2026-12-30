extends RefCounted
## Icônes des pouvoirs, dessinées en vectoriel (aucune image à fournir).

const Abilities = preload("res://game/abilities.gd")

const TINTS: Array[Color] = [
	Color("ffd166"), Color("7bc950"), Color("e8c39e"), Color("a5a5b5"),
	Color("9b5de5"), Color("00d5ff"), Color("ff6b6b"), Color("4dabf7"),
	Color("ff922b"), Color("d0d7e2"), Color("b2f2ff"), Color("ff5d8f"),
	Color("63e6be"), Color("ffe066"),
]


## c : centre, s : demi-taille.
static func draw(ci: CanvasItem, ability: int, c: Vector2, s: float) -> void:
	var col := TINTS[ability]
	var w := maxf(2.0, s * 0.16)
	match ability:
		Abilities.DASH:
			for i in 3:
				var x := (i - 1) * s * 0.5
				ci.draw_polyline([c + Vector2(x - s * 0.25, -s * 0.6), c + Vector2(x + s * 0.25, 0),
						c + Vector2(x - s * 0.25, s * 0.6)], col, w, true)
		Abilities.GRENADE:
			ci.draw_circle(c + Vector2(0, s * 0.15), s * 0.55, col, true, -1.0, true)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.2, -s * 0.65), Vector2(s * 0.4, s * 0.35)), col)
			ci.draw_line(c + Vector2(s * 0.15, -s * 0.6), c + Vector2(s * 0.6, -s * 0.3), col, w, true)
		Abilities.ARROW:
			_arrow(ci, c + Vector2(-s, s) * 0.6, c + Vector2(s, -s) * 0.65, s, col, w)
		Abilities.ROCK:
			var pts := PackedVector2Array()
			for i in 7:
				pts.append(c + Vector2.from_angle(i * TAU / 7.0) * s * (0.75 if i % 2 else 0.62))
			ci.draw_colored_polygon(pts, col)
			ci.draw_line(c + Vector2(-s * 0.2, -s * 0.3), c + Vector2(s * 0.1, s * 0.1), Color(0, 0, 0, 0.4), w, true)
		Abilities.BLACK_HOLE:
			ci.draw_circle(c, s * 0.38, Color.BLACK, true, -1.0, true)
			ci.draw_arc(c, s * 0.5, 0, TAU, 28, col, w, true)
			ci.draw_arc(c, s * 0.78, 0.3, 2.4, 16, col, w * 0.7, true)
			ci.draw_arc(c, s * 0.78, 3.44, 5.5, 16, col, w * 0.7, true)
		Abilities.BLINK:
			ci.draw_arc(c + Vector2(-s * 0.45, s * 0.35), s * 0.28, 0, TAU, 20, Color(col, 0.5), w * 0.7, true)
			ci.draw_circle(c + Vector2(s * 0.42, -s * 0.38), s * 0.32, col, true, -1.0, true)
			ci.draw_dashed_line(c + Vector2(-s * 0.25, s * 0.18), c + Vector2(s * 0.2, -s * 0.2), col, w * 0.7, s * 0.14)
		Abilities.GROW:
			_arrow(ci, c + Vector2(s, -s) * 0.1, c + Vector2(s, -s) * 0.7, s, col, w)
			_arrow(ci, c + Vector2(-s, s) * 0.1, c + Vector2(-s, s) * 0.7, s, col, w)
		Abilities.SHRINK:
			_arrow(ci, c + Vector2(s, -s) * 0.75, c + Vector2(s, -s) * 0.12, s, col, w)
			_arrow(ci, c + Vector2(-s, s) * 0.75, c + Vector2(-s, s) * 0.12, s, col, w)
		Abilities.MINE:
			ci.draw_circle(c, s * 0.42, col, true, -1.0, true)
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8.0)
				ci.draw_line(c + d * s * 0.4, c + d * s * 0.75, col, w, true)
			ci.draw_circle(c, s * 0.15, Color("c1121f"), true, -1.0, true)
		Abilities.INVISIBLE:
			for i in 10:
				ci.draw_arc(c, s * 0.6, i * TAU / 10.0, i * TAU / 10.0 + 0.36, 5, col, w, true)
			ci.draw_circle(c + Vector2(-s * 0.2, -s * 0.1), s * 0.1, col, true, -1.0, true)
			ci.draw_circle(c + Vector2(s * 0.2, -s * 0.1), s * 0.1, col, true, -1.0, true)
		Abilities.GUST:
			for i in 3:
				ci.draw_arc(c - Vector2(s * 0.6, 0), s * (0.45 + i * 0.38), -0.75, 0.75, 14, col, w, true)
		Abilities.MISSILE:
			var d := Vector2(1, -1).normalized()
			var n := d.orthogonal()
			ci.draw_colored_polygon([c + d * s * 0.85, c + n * s * 0.28 + d * s * 0.3, c + n * s * 0.28 - d * s * 0.5,
					c - n * s * 0.28 - d * s * 0.5, c - n * s * 0.28 + d * s * 0.3], col)
			ci.draw_line(c - d * s * 0.55, c - d * s * 0.9, Color("ffd166"), w * 1.4, true)
		Abilities.PLATFORM:
			ci.draw_line(c + Vector2(-s * 0.5, s * 0.25), c + Vector2(s * 0.5, s * 0.25), col, s * 0.42, true)
			ci.draw_circle(c + Vector2(-s * 0.5, s * 0.25), s * 0.21, col, true, -1.0, true)
			ci.draw_circle(c + Vector2(s * 0.5, s * 0.25), s * 0.21, col, true, -1.0, true)
			ci.draw_line(c + Vector2(0, -s * 0.65), c + Vector2(0, -s * 0.15), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.25, -s * 0.4), c + Vector2(s * 0.25, -s * 0.4), col, w, true)
		Abilities.REVIVE:
			ci.draw_arc(c + Vector2(0, -s * 0.38), s * 0.27, 0, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(0, -s * 0.1), c + Vector2(0, s * 0.75), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.42, s * 0.15), c + Vector2(s * 0.42, s * 0.15), col, w, true)


static func _arrow(ci: CanvasItem, from: Vector2, to: Vector2, s: float, col: Color, w: float) -> void:
	var d := (to - from).normalized()
	ci.draw_line(from, to, col, w, true)
	ci.draw_line(to, to - d.rotated(0.6) * s * 0.4, col, w, true)
	ci.draw_line(to, to - d.rotated(-0.6) * s * 0.4, col, w, true)
