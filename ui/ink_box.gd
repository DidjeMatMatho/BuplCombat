extends StyleBox
## Rectangle découpé à la main : aucun coin n'est tout à fait droit.

const Ink = preload("res://ui/ink.gd")

var fill := Color.WHITE
var line := 0.0                 ## Épaisseur du contour, 0 pour aucun.
var drop := 0.0                 ## Tranche visible sous le bouton.
var underline := false


func _draw(to: RID, rect: Rect2) -> void:
	var pick := int(rect.size.x * 3.0 + rect.size.y)
	var o := []
	for i in 6:
		o.append(sin(pick * 1.3 + i * 2.1) * minf(3.0, rect.size.y * 0.05))
	var a := rect.position
	var b := rect.end
	var pts := PackedVector2Array([a + Vector2(o[0], o[1]), Vector2((a.x + b.x) * 0.45, a.y - o[2] * 0.6), Vector2(b.x + o[2], a.y + o[3]),
			b + Vector2(o[4], o[5]), Vector2((a.x + b.x) * 0.6, b.y + o[1] * 0.6), Vector2(a.x + o[3], b.y + o[0])])
	if drop > 0.0:
		var under := pts.duplicate()
		for i in under.size():
			under[i] += Vector2(drop * 0.5, drop)
		RenderingServer.canvas_item_add_polygon(to, under, [Ink.INK])
	if fill.a > 0.0:
		RenderingServer.canvas_item_add_polygon(to, pts, [fill])
	if line > 0.0:
		pts.append(pts[0])
		RenderingServer.canvas_item_add_polyline(to, pts, [Ink.INK], line, true)
	if underline:
		var y := b.y - 5.0
		RenderingServer.canvas_item_add_polyline(to, [Vector2(a.x + 6, y), Vector2(a.x + rect.size.x * 0.4, y + 4), Vector2(b.x - 8, y - 2)], [Ink.INK], 5.0, true)
