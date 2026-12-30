extends RefCounted
## Chapeaux des slimes, dessinés en vectoriel. L'indice sert d'identifiant réseau.

const LIST: Array[String] = [
	"Aucun", "Casquette", "Haut-de-forme", "Sorcier", "Viking", "Chef", "Nœud", "Hélice",
	"Antennes", "Halo", "Cornes", "Fleur", "Pirate",
]


## at : sommet de la tête, up : vers le haut, s : rayon du slime, look : -1 ou 1.
static func draw(ci: CanvasItem, hat: int, at: Vector2, up: Vector2, s: float, look: float, clock: float, alpha := 1.0) -> void:
	if hat <= 0 or hat >= LIST.size():
		return
	var right := Vector2(-up.y, up.x)
	ci.draw_set_transform_matrix(Transform2D(right * s, -up * s, at))
	var ink := Color(Color("2a2326"), alpha)
	match hat:
		1:
			_poly(ci, _dome(0.62, 0.55), Color(Color("c93f35"), alpha), ink)
			_poly(ci, [Vector2(0.3 * look, 0.02), Vector2(1.1 * look, 0.04), Vector2(1.05 * look, -0.14), Vector2(0.4 * look, -0.16)], Color(Color("93302a"), alpha), ink)
			ci.draw_circle(Vector2(0, -0.55), 0.09, Color(1, 1, 1, alpha))
		2:
			_poly(ci, [Vector2(-0.45, 0), Vector2(-0.5, -0.95), Vector2(0.5, -0.95), Vector2(0.45, 0)], Color(Color("3a3340"), alpha), ink)
			_poly(ci, [Vector2(-0.46, -0.08), Vector2(-0.48, -0.3), Vector2(0.48, -0.3), Vector2(0.46, -0.08)], Color(Color("c93f35"), alpha), ink)
			_poly(ci, [Vector2(-0.85, 0.05), Vector2(-0.85, -0.08), Vector2(0.85, -0.08), Vector2(0.85, 0.05)], Color(Color("3a3340"), alpha), ink)
		3:
			var tip := Vector2(-0.35 * look + sin(clock * 3.0) * 0.08, -1.5)
			_poly(ci, [Vector2(-0.6, 0), Vector2(-0.25, -0.8), tip, Vector2(0.2, -0.8), Vector2(0.6, 0)], Color(Color("5b5488"), alpha), ink)
			_poly(ci, [Vector2(-0.95, 0.08), Vector2(-0.8, -0.1), Vector2(0.8, -0.1), Vector2(0.95, 0.08)], Color(Color("454070"), alpha), ink)
			for p: Vector2 in [Vector2(-0.12, -0.4), Vector2(0.16, -0.62), Vector2(-0.05, -0.95)]:
				ci.draw_circle(p, 0.07, Color(Color("ecb935"), alpha))
		4:
			for side: float in [-1.0, 1.0]:
				_poly(ci, [Vector2(0.5 * side, -0.1), Vector2(0.95 * side, -0.25), Vector2(1.0 * side, -0.85), Vector2(0.75 * side, -0.45), Vector2(0.45 * side, -0.4)], Color(Color("fff1d6"), alpha), ink)
			_poly(ci, _dome(0.64, 0.6), Color(Color("a39a90"), alpha), ink)
			_poly(ci, [Vector2(-0.68, 0.04), Vector2(-0.68, -0.14), Vector2(0.68, -0.14), Vector2(0.68, 0.04)], Color(Color("c89b3c"), alpha), ink)
		5:
			for p: Vector2 in [Vector2(-0.38, -0.68), Vector2(0.38, -0.68), Vector2(0, -0.85)]:
				ci.draw_circle(p, 0.38, ink)
				ci.draw_circle(p, 0.33, Color(1, 1, 1, alpha))
			_poly(ci, [Vector2(-0.5, 0), Vector2(-0.5, -0.6), Vector2(0.5, -0.6), Vector2(0.5, 0)], Color(0.93, 0.94, 0.97, alpha), ink)
		6:
			for side: float in [-1.0, 1.0]:
				_poly(ci, [Vector2(0, -0.12), Vector2(0.65 * side, -0.48), Vector2(0.72 * side, 0.14)], Color(Color("e58ba0"), alpha), ink)
			ci.draw_circle(Vector2(0, -0.13), 0.17, Color(Color("b55a72"), alpha))
		7:
			_poly(ci, _dome(0.55, 0.45), Color(Color("ecb935"), alpha), ink)
			_poly(ci, [Vector2(-0.18, -0.42), Vector2(-0.2, 0), Vector2(0.2, 0), Vector2(0.18, -0.42)], Color(Color("3565b5"), alpha), ink)
			ci.draw_line(Vector2(0, -0.42), Vector2(0, -0.72), ink, 0.08)
			var w := cos(clock * 16.0) * 0.75
			ci.draw_line(Vector2(-w, -0.74), Vector2(w, -0.74), Color(Color("c93f35"), alpha), 0.13)
		8:
			for side: float in [-1.0, 1.0]:
				var tip := Vector2(0.45 * side + sin(clock * 5.0 + side) * 0.08, -0.85)
				ci.draw_line(Vector2(0.2 * side, 0.05), tip, ink, 0.09)
				ci.draw_circle(tip, 0.17, ink)
				ci.draw_circle(tip, 0.12, Color(Color("a9bf4a"), alpha))
		9:
			var y := -0.42 + sin(clock * 2.5) * 0.06
			var pts := PackedVector2Array()
			for i in 25:
				pts.append(Vector2(cos(i * TAU / 24.0) * 0.6, y + sin(i * TAU / 24.0) * 0.17))
			ci.draw_polyline(pts, ink, 0.25)
			ci.draw_polyline(pts, Color(Color("ecc557"), alpha), 0.11)
		10:
			for side: float in [-1.0, 1.0]:
				_poly(ci, [Vector2(0.22 * side, 0.05), Vector2(0.35 * side, -0.35), Vector2(0.68 * side, -0.72), Vector2(0.72 * side, -0.25), Vector2(0.58 * side, 0.12)], Color(Color("b8453b"), alpha), ink)
		11:
			ci.draw_line(Vector2(0, 0.05), Vector2(0.05, -0.5), Color(Color("3f8f4f"), alpha), 0.09)
			for i in 6:
				ci.draw_circle(Vector2(0.05, -0.62) + Vector2.from_angle(i * TAU / 6.0 + clock * 0.6) * 0.24, 0.17, Color(Color("eda0b4"), alpha))
			ci.draw_circle(Vector2(0.05, -0.62), 0.15, Color(Color("ecb935"), alpha))
		12:
			_poly(ci, [Vector2(-0.95, -0.1), Vector2(-0.5, -0.5), Vector2(0, -0.78), Vector2(0.5, -0.5), Vector2(0.95, -0.1), Vector2(0.5, 0.06), Vector2(-0.5, 0.06)], Color(Color("22232e"), alpha), ink)
			ci.draw_circle(Vector2(0, -0.36), 0.17, Color(1, 1, 1, alpha))
			ci.draw_line(Vector2(-0.22, -0.13), Vector2(0.22, -0.2), Color(1, 1, 1, alpha), 0.07)
	ci.draw_set_transform_matrix(Transform2D.IDENTITY)


static func _dome(w: float, h: float) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in 13:
		var a := PI * i / 12.0
		pts.append(Vector2(-cos(a) * w, -sin(a) * h + 0.02))
	return pts


static func _poly(ci: CanvasItem, pts: PackedVector2Array, color: Color, ink: Color) -> void:
	ci.draw_colored_polygon(pts, color)
	pts.append(pts[0])
	ci.draw_polyline(pts, ink, 0.12)
