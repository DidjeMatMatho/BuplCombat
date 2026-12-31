extends RefCounted
## Le trait commun à tout le jeu : aplats, contour d'encre plus épais en bas à droite,
## formes jamais tout à fait rondes. Le léger tremblement est ajouté par game/boil.gd.

const INK := Color("2a2326")
const PAPER := Color("f7f1e1")

## Visage de chaque couleur de slime : [yeux, bouche].
## Yeux : 0 points, 1 ronds dépareillés, 2 cyclope, 3 paupières lourdes, 4 points très écartés.
## Bouche : 0 trait, 1 deux dents, 2 de travers, 3 petite moue, 4 rien.
const FACES := [[1, 0], [0, 2], [2, 1], [3, 0], [4, 1], [1, 3], [0, 4], [3, 2], [2, 0], [4, 4], [1, 1], [0, 3]]


## Aplat cerné. w : épaisseur moyenne du trait.
static func shape(ci: CanvasItem, pts: PackedVector2Array, fill: Color, w := 4.0) -> void:
	var line := pts.duplicate()
	line.append(pts[0])
	var shift := Vector2(w, w * 1.6) * 0.22
	for i in line.size():
		line[i] += shift
	ci.draw_polyline(line, Color(INK, fill.a), w * 2.0, true)
	ci.draw_colored_polygon(pts, fill)


## Rond imparfait, toujours le même pour une même graine.
static func blot(c: Vector2, r: float, pick := 0, sides := 18) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in sides:
		var a := i * TAU / sides
		pts.append(c + Vector2.from_angle(a) * r * (1.0 + 0.05 * sin(a * 2.0 + pick * 1.7) + 0.035 * sin(a * 3.0 + pick * 2.9)))
	return pts


## Trait de pinceau : plus fin aux deux bouts.
static func stroke(ci: CanvasItem, a: Vector2, b: Vector2, w: float, color: Color) -> void:
	var n := (b - a).orthogonal().normalized() * w * 0.5
	if n == Vector2.ZERO:
		return
	ci.draw_colored_polygon([a, a.lerp(b, 0.22) + n, a.lerp(b, 0.7) + n * 0.8, b, a.lerp(b, 0.62) - n, a.lerp(b, 0.2) - n * 0.7], color)


## Bâtons de comptage : quatre traits et une barre.
static func tally(ci: CanvasItem, at: Vector2, count: int, color: Color, h := 22.0) -> float:
	var x := at.x
	for i in count:
		if i % 5 == 4:
			stroke(ci, Vector2(x - 27, at.y + h * 0.75), Vector2(x + 1, at.y + h * 0.2), 4.5, color)
			x += 9.0
		else:
			var lean := [1.5, -1.0, 2.5, 0.0][i % 4] as float
			stroke(ci, Vector2(x + lean, at.y), Vector2(x - lean, at.y + h + i % 3), 4.5, color)
			x += 7.0
	return x - at.x


## mood : 0 calme, 1 concentré, 2 en chute, 3 content, 4 mort.
static func face(ci: CanvasItem, kind: int, c: Vector2, r: float, up: Vector2, gaze: Vector2, mood: int, blink: bool, alpha := 1.0) -> void:
	var right := Vector2(-up.y, up.x)
	var ink := Color(INK, alpha)
	var white := Color(PAPER, alpha)
	var set_of: Array = FACES[posmod(kind, FACES.size())]
	var type: int = set_of[0]
	var mid := c + up * r * 0.2 + gaze * r * 0.24
	var gap: float = [0.27, 0.31, 0.0, 0.3, 0.46][type]
	for side: float in ([0.0] if type == 2 else [-1.0, 1.0]):
		var eye := mid + right * side * r * gap + up * r * (0.04 * side)
		var size := r * ([0.12, 0.2 + side * 0.05, 0.34, 0.22, 0.11][type] as float)
		if mood == 4:
			for turn: float in [0.8, -0.8]:
				var d := right.rotated(turn) * r * 0.17
				ci.draw_line(eye - d, eye + d, ink, r * 0.1, true)
			continue
		if blink or mood == 3:
			var lift := up * r * (0.12 if mood == 3 else -0.03)
			ci.draw_polyline([eye - right * r * 0.17, eye + lift, eye + right * r * 0.17], ink, r * 0.1, true)
			continue
		if mood == 2:
			size *= 1.3
		if type in [0, 4]:
			ci.draw_circle(eye, size, ink, true, -1.0, true)
		else:
			ci.draw_circle(eye, size + r * 0.07, ink, true, -1.0, true)
			ci.draw_circle(eye, size, white, true, -1.0, true)
			ci.draw_circle(eye + gaze * size * 0.5, size * 0.42, ink, true, -1.0, true)
			if type == 3:
				ci.draw_line(eye - right * (size + r * 0.07) + up * size * 0.3, eye + right * (size + r * 0.07) + up * size * 0.3, ink, r * 0.1, true)
		if mood == 1:
			var tilt := side if side != 0.0 else 0.0
			ci.draw_line(eye - right * r * 0.2 + up * r * (0.34 - tilt * 0.09), eye + right * r * 0.2 + up * r * (0.34 + tilt * 0.09), ink, r * 0.12, true)
	var mouth := c - up * r * 0.24 + gaze * r * 0.2
	if mood == 2:
		ci.draw_circle(mouth, r * 0.13, ink, true, -1.0, true)
		return
	if mood == 3:
		ci.draw_polyline([mouth - right * r * 0.26 + up * r * 0.08, mouth - right * r * 0.1 - up * r * 0.08, mouth + right * r * 0.12 - up * r * 0.07, mouth + right * r * 0.26 + up * r * 0.1], ink, r * 0.1, true)
		return
	match int(set_of[1]):
		0: ci.draw_line(mouth - right * r * 0.15, mouth + right * r * 0.17, ink, r * 0.09, true)
		1:
			ci.draw_line(mouth - right * r * 0.22, mouth + right * r * 0.2, ink, r * 0.09, true)
			for x: float in [-0.08, 0.07]:
				ci.draw_line(mouth + right * r * x, mouth + right * r * x - up * r * 0.15, ink, r * 0.17)
				ci.draw_line(mouth + right * r * x, mouth + right * r * x - up * r * 0.12, white, r * 0.1)
		2: ci.draw_polyline([mouth - right * r * 0.2 - up * r * 0.06, mouth, mouth + right * r * 0.22 + up * r * 0.07], ink, r * 0.09, true)
		3: ci.draw_polyline([mouth - right * r * 0.12 - up * r * 0.07, mouth, mouth + right * r * 0.12 - up * r * 0.06], ink, r * 0.09, true)
