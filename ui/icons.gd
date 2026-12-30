extends RefCounted
## Icônes des pouvoirs, dessinées en vectoriel (aucune image à fournir).

const Abilities = preload("res://game/abilities.gd")

## Trois familles : frapper, s'en sortir, embêter le monde.
const HIT := Color("c93f35")
const MOVE := Color("2f79a3")
const MESS := Color("4c8650")
const FAMILIES: Array[Array] = [
	["Taper", [Abilities.DASH, Abilities.GRENADE, Abilities.BOW, Abilities.MISSILE, Abilities.BEAM, Abilities.MINE, Abilities.TESLA, Abilities.SPIKE, Abilities.METEOR, Abilities.ROLL]],
	["S'en sortir", [Abilities.TELEPORT, Abilities.GRAPPLE, Abilities.DRILL, Abilities.ENGINE, Abilities.ROCK, Abilities.INVISIBLE, Abilities.SMOKE, Abilities.REVIVE]],
	["Embêter le monde", [Abilities.GUST, Abilities.MAGNET, Abilities.PUSH, Abilities.THROW, Abilities.PLATFORM, Abilities.GROWTH, Abilities.SHRINK, Abilities.BLINK_GUN, Abilities.DUPLICATOR, Abilities.BLACK_HOLE, Abilities.TIME_STOP]],
]
const TINTS: Array[Color] = [
	DARK, HIT, HIT, HIT, MOVE, MESS, MESS, MESS, MOVE, HIT, HIT, MESS, MOVE, MESS, MOVE,
	HIT, MESS, MESS, MOVE, HIT, MESS, MESS, HIT, HIT, MOVE, MOVE, MOVE, HIT, MESS, MESS,
]
const DARK := Color("2a2326")


## c : centre, s : demi-taille.
static func draw(ci: CanvasItem, ability: int, c: Vector2, s: float, alpha := 1.0) -> void:
	var col := Color(TINTS[ability], alpha)
	var dim := Color(col, alpha * 0.5)
	var dark := Color(DARK, alpha)
	var w := maxf(2.0, s * 0.16)
	match ability:
		Abilities.RANDOM:
			_round_rect(ci, c, s * 0.68, col)
			for p: Vector2 in [Vector2(-0.34, -0.34), Vector2(0.34, 0.34), Vector2.ZERO, Vector2(0.34, -0.34), Vector2(-0.34, 0.34)]:
				ci.draw_circle(c + p * s, s * 0.13, Color(Color("f7f1e1"), alpha), true, -1.0, true)
		Abilities.DASH:
			for i in 3:
				var x := (i - 1) * s * 0.5
				ci.draw_polyline([c + Vector2(x - s * 0.25, -s * 0.6), c + Vector2(x + s * 0.25, 0),
						c + Vector2(x - s * 0.25, s * 0.6)], Color(col, alpha * (0.4 + i * 0.3)), w * 1.2, true)
		Abilities.GRENADE, Abilities.SMOKE:
			ci.draw_circle(c + Vector2(0, s * 0.18), s * 0.55, col, true, -1.0, true)
			ci.draw_rect(Rect2(c + Vector2(-s * 0.2, -s * 0.62), Vector2(s * 0.4, s * 0.32)), col)
			ci.draw_arc(c + Vector2(s * 0.32, -s * 0.5), s * 0.2, 0, TAU, 14, col, w * 0.7, true)
			if ability == Abilities.SMOKE:
				for p: Vector2 in [Vector2(-0.62, -0.42), Vector2(-0.3, -0.72), Vector2(-0.75, -0.72)]:
					ci.draw_circle(c + p * s, s * 0.2, dim, true, -1.0, true)
			else:
				ci.draw_arc(c + Vector2(0, s * 0.18), s * 0.36, PI * 1.05, PI * 1.5, 10, Color(1, 1, 1, alpha * 0.7), w * 0.7, true)
		Abilities.BOW:
			ci.draw_arc(c + Vector2(-s, s) * 0.12, s * 0.75, -PI * 0.72, PI * 0.22, 20, col, w, true)
			ci.draw_line(c + Vector2(-0.59, -0.46) * s, c + Vector2(0.46, 0.59) * s, dim, w * 0.5, true)
			_arrow(ci, c + Vector2(-s, s) * 0.6, c + Vector2(s, -s) * 0.75, s, col, w)
		Abilities.ENGINE:
			ci.draw_colored_polygon([c + Vector2(-0.3, -0.75) * s, c + Vector2(0.3, -0.75) * s, c + Vector2(0.3, -0.1) * s,
					c + Vector2(0.55, 0.25) * s, c + Vector2(-0.55, 0.25) * s, c + Vector2(-0.3, -0.1) * s], col)
			ci.draw_colored_polygon([c + Vector2(-0.35, 0.32) * s, c + Vector2(0.35, 0.32) * s, c + Vector2(0, 0.95) * s], Color(Color("e0a92e"), alpha))
		Abilities.BLINK_GUN:
			ci.draw_circle(c, s * 0.62, col, true, -1.0, true)
			ci.draw_circle(c + Vector2(s * 0.24, -s * 0.12), s * 0.5, dark, true, -1.0, true)
			ci.draw_arc(c, s * 0.8, -1.2, 0.9, 12, dim, w * 0.6, true)
		Abilities.GUST:
			for i in 3:
				ci.draw_arc(c - Vector2(s * 0.6, 0), s * (0.45 + i * 0.38), -0.75, 0.75, 14, Color(col, alpha * (1.0 - i * 0.22)), w, true)
		Abilities.GROWTH:
			_arrow(ci, c + Vector2(s, -s) * 0.1, c + Vector2(s, -s) * 0.7, s, col, w)
			_arrow(ci, c + Vector2(-s, s) * 0.1, c + Vector2(-s, s) * 0.7, s, col, w)
		Abilities.SHRINK:
			_arrow(ci, c + Vector2(s, -s) * 0.75, c + Vector2(s, -s) * 0.12, s, col, w)
			_arrow(ci, c + Vector2(-s, s) * 0.75, c + Vector2(-s, s) * 0.12, s, col, w)
		Abilities.ROCK:
			var pts := PackedVector2Array()
			for i in 7:
				pts.append(c + Vector2.from_angle(i * TAU / 7.0) * s * (0.78 if i % 2 else 0.66))
			ci.draw_colored_polygon(pts, col)
			ci.draw_polyline([c + Vector2(-0.3, -0.4) * s, c + Vector2(0.0, -0.05) * s, c + Vector2(-0.1, 0.25) * s], Color(dark, alpha * 0.6), w * 0.7, true)
			ci.draw_line(c + Vector2(0.0, -0.05) * s, c + Vector2(0.32, 0.0) * s, Color(dark, alpha * 0.6), w * 0.7, true)
		Abilities.MISSILE:
			var d := Vector2(1, -1).normalized()
			var n := d.orthogonal()
			ci.draw_colored_polygon([c + d * s * 0.9, c + n * s * 0.28 + d * s * 0.3, c + n * s * 0.28 - d * s * 0.5,
					c - n * s * 0.28 - d * s * 0.5, c - n * s * 0.28 + d * s * 0.3], col)
			for side: float in [-1.0, 1.0]:
				ci.draw_colored_polygon([c + n * side * s * 0.25 - d * s * 0.15, c + n * side * s * 0.6 - d * s * 0.6, c + n * side * s * 0.25 - d * s * 0.5], dim)
			ci.draw_line(c - d * s * 0.55, c - d * s * 0.95, Color(Color("e0a92e"), alpha), w * 1.4, true)
		Abilities.SPIKE:
			ci.draw_colored_polygon([c + Vector2(-0.3, 0.4) * s, c + Vector2(0, -0.9) * s, c + Vector2(0.3, 0.4) * s], col)
			ci.draw_colored_polygon([c + Vector2(-0.68, 0.4) * s, c + Vector2(-0.45, -0.2) * s, c + Vector2(-0.25, 0.4) * s], dim)
			ci.draw_colored_polygon([c + Vector2(0.68, 0.4) * s, c + Vector2(0.45, -0.2) * s, c + Vector2(0.25, 0.4) * s], dim)
			ci.draw_line(c + Vector2(-0.8, 0.52) * s, c + Vector2(0.8, 0.52) * s, col, w * 1.3, true)
		Abilities.TIME_STOP:
			ci.draw_arc(c, s * 0.7, 0, TAU, 30, col, w, true)
			ci.draw_line(c, c + Vector2(0, -0.48) * s, col, w, true)
			ci.draw_line(c, c + Vector2(0.34, 0.14) * s, col, w, true)
			for i in 4:
				ci.draw_circle(c + Vector2.from_angle(i * PI / 2) * s * 0.52, w * 0.4, dim)
		Abilities.PLATFORM:
			_capsule(ci, c + Vector2(0, s * 0.3), s * 0.5, s * 0.24, col)
			_arrow(ci, c + Vector2(0, 0.0) * s, c + Vector2(0, -0.75) * s, s * 0.8, dim, w)
		Abilities.REVIVE:
			ci.draw_arc(c + Vector2(0, -s * 0.38), s * 0.27, 0, TAU, 20, col, w, true)
			ci.draw_line(c + Vector2(0, -s * 0.1), c + Vector2(0, s * 0.8), col, w, true)
			ci.draw_line(c + Vector2(-s * 0.42, s * 0.15), c + Vector2(s * 0.42, s * 0.15), col, w, true)
		Abilities.ROLL:
			ci.draw_circle(c + Vector2(0.12, 0) * s, s * 0.45, col, true, -1.0, true)
			ci.draw_arc(c + Vector2(0.12, 0) * s, s * 0.72, -2.4, 0.4, 18, col, w * 0.8, true)
			for i in 3:
				ci.draw_line(c + Vector2(-0.95, -0.2 + i * 0.3) * s, c + Vector2(-0.5, -0.2 + i * 0.3) * s, dim, w * 0.7, true)
			ci.draw_line(c + Vector2(-0.6, 0.7) * s, c + Vector2(0.8, 0.7) * s, dim, w * 0.8, true)
		Abilities.BLACK_HOLE:
			ci.draw_arc(c, s * 0.5, 0, TAU, 28, col, w, true)
			ci.draw_circle(c, s * 0.4, dark, true, -1.0, true)
			ci.draw_arc(c, s * 0.8, 0.3, 2.4, 16, dim, w * 0.8, true)
			ci.draw_arc(c, s * 0.8, 3.44, 5.5, 16, dim, w * 0.8, true)
		Abilities.INVISIBLE:
			for i in 10:
				ci.draw_arc(c, s * 0.64, i * TAU / 10.0, i * TAU / 10.0 + 0.36, 5, col, w, true)
			ci.draw_circle(c + Vector2(-s * 0.22, -s * 0.1), s * 0.12, col, true, -1.0, true)
			ci.draw_circle(c + Vector2(s * 0.22, -s * 0.1), s * 0.12, col, true, -1.0, true)
		Abilities.METEOR:
			for i in 3:
				var o := Vector2(-0.35 + i * 0.35, -0.1) * s
				ci.draw_line(c + o + Vector2(-0.12, -0.8) * s, c + o, Color(Color("e0a92e"), alpha * 0.8), w * 0.9, true)
			ci.draw_circle(c + Vector2(0, 0.25) * s, s * 0.46, col, true, -1.0, true)
			ci.draw_circle(c + Vector2(-0.12, 0.15) * s, s * 0.13, Color(dark, alpha * 0.45), true, -1.0, true)
			ci.draw_line(c + Vector2(-0.8, 0.82) * s, c + Vector2(0.8, 0.82) * s, dim, w * 0.8, true)
		Abilities.THROW:
			_round_rect(ci, c + Vector2(0.28, -0.35) * s, s * 0.36, col)
			ci.draw_arc(c + Vector2(-0.1, 0.55) * s, s * 0.75, -PI * 0.95, -PI * 0.5, 12, dim, w * 0.8, true)
			ci.draw_circle(c + Vector2(-0.55, 0.5) * s, s * 0.26, dim, true, -1.0, true)
		Abilities.PUSH:
			_capsule(ci, c, s * 0.3, s * 0.2, col)
			for d: Vector2 in [Vector2.UP, Vector2.DOWN, Vector2.LEFT * 1.1, Vector2.RIGHT * 1.1]:
				var tip := c + d * s * 0.88
				var n := d.normalized().orthogonal() * s * 0.24
				ci.draw_colored_polygon([tip, tip - d.normalized() * s * 0.28 + n, tip - d.normalized() * s * 0.28 - n], dim)
		Abilities.TESLA:
			ci.draw_colored_polygon([c + Vector2(0.15, -0.9) * s, c + Vector2(-0.5, 0.12) * s, c + Vector2(-0.05, 0.12) * s,
					c + Vector2(-0.2, 0.9) * s, c + Vector2(0.5, -0.18) * s, c + Vector2(0.05, -0.18) * s], col)
		Abilities.MINE:
			ci.draw_circle(c, s * 0.42, col, true, -1.0, true)
			for i in 8:
				var d := Vector2.from_angle(i * TAU / 8.0)
				ci.draw_line(c + d * s * 0.4, c + d * s * 0.75, col, w, true)
			ci.draw_circle(c, s * 0.17, Color(Color("c1121f"), alpha), true, -1.0, true)
		Abilities.TELEPORT:
			ci.draw_arc(c, s * 0.62, 0.35, 2.75, 16, col, w, true)
			ci.draw_arc(c, s * 0.62, 0.35 + PI, 2.75 + PI, 16, dim, w, true)
			for i in 2:
				var a := 0.2 + i * PI
				var at := c + Vector2.from_angle(a) * s * 0.62
				var d := Vector2.from_angle(a - PI / 2)
				ci.draw_colored_polygon([at + d * s * 0.32, at + d.orthogonal() * s * 0.24, at - d.orthogonal() * s * 0.24], col if i == 0 else dim)
			ci.draw_circle(c, s * 0.17, col, true, -1.0, true)
		Abilities.DRILL:
			ci.draw_colored_polygon([c + Vector2(-0.55, -0.35) * s, c + Vector2(0.55, -0.35) * s, c + Vector2(0, 0.95) * s], col)
			ci.draw_rect(Rect2(c + Vector2(-0.42, -0.8) * s, Vector2(0.84, 0.36) * s), dim)
			for i in 3:
				var y := -0.12 + i * 0.3
				var x := 0.42 - i * 0.13
				ci.draw_line(c + Vector2(-x, y - 0.06) * s, c + Vector2(x, y + 0.12) * s, Color(dark, alpha * 0.55), w * 0.6, true)
		Abilities.GRAPPLE:
			ci.draw_line(c + Vector2(-0.8, 0.8) * s, c + Vector2(0.15, -0.15) * s, dim, w * 0.7, true)
			ci.draw_arc(c + Vector2(0.3, -0.3) * s, s * 0.42, -PI * 0.95, PI * 0.45, 16, col, w, true)
			ci.draw_line(c + Vector2(0.1, -0.1) * s, c + Vector2(0.72, -0.72) * s, col, w, true)
		Abilities.BEAM:
			ci.draw_line(c + Vector2(-0.4, 0.4) * s, c + Vector2(0.85, -0.85) * s, dim, w * 2.6, true)
			ci.draw_line(c + Vector2(-0.4, 0.4) * s, c + Vector2(0.85, -0.85) * s, Color(1, 1, 1, alpha), w, true)
			ci.draw_circle(c + Vector2(-0.45, 0.45) * s, s * 0.32, col, true, -1.0, true)
		Abilities.DUPLICATOR:
			_round_rect(ci, c + Vector2(-0.22, -0.22) * s, s * 0.44, dim)
			_round_rect(ci, c + Vector2(0.22, 0.22) * s, s * 0.44, col)
			ci.draw_line(c + Vector2(0.22, 0.0) * s, c + Vector2(0.22, 0.44) * s, Color(Color("f7f1e1"), alpha), w * 0.8, true)
			ci.draw_line(c + Vector2(0.0, 0.22) * s, c + Vector2(0.44, 0.22) * s, Color(Color("f7f1e1"), alpha), w * 0.8, true)
		Abilities.MAGNET:
			ci.draw_arc(c + Vector2(0, 0.12) * s, s * 0.46, 0, PI, 18, col, w * 2.0, true)
			for side: float in [-1.0, 1.0]:
				ci.draw_line(c + Vector2(0.46 * side, 0.14) * s, c + Vector2(0.46 * side, -0.32) * s, col, w * 2.0)
				ci.draw_line(c + Vector2(0.46 * side, -0.32) * s, c + Vector2(0.46 * side, -0.6) * s, Color(Color("aaa391"), alpha), w * 2.0)


static func _arrow(ci: CanvasItem, from: Vector2, to: Vector2, s: float, col: Color, w: float) -> void:
	var d := (to - from).normalized()
	ci.draw_line(from, to, col, w, true)
	ci.draw_line(to, to - d.rotated(0.6) * s * 0.4, col, w, true)
	ci.draw_line(to, to - d.rotated(-0.6) * s * 0.4, col, w, true)


static func _round_rect(ci: CanvasItem, c: Vector2, h: float, col: Color) -> void:
	var pts := PackedVector2Array()
	for i in 4:
		var corner := Vector2(1, 1).rotated(i * PI / 2) * h * 0.72
		for j in 5:
			pts.append(c + corner + Vector2.from_angle(i * PI / 2 + j * PI / 8.0) * h * 0.28)
	ci.draw_colored_polygon(pts, col)


static func _capsule(ci: CanvasItem, c: Vector2, half: float, r: float, col: Color) -> void:
	ci.draw_line(c - Vector2(half, 0), c + Vector2(half, 0), col, r * 2.0)
	ci.draw_circle(c - Vector2(half, 0), r, col, true, -1.0, true)
	ci.draw_circle(c + Vector2(half, 0), r, col, true, -1.0, true)
