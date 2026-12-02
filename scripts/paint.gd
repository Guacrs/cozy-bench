extends RefCounted

## Small drawing kit shared by the bench, the gadgets, and the menus.
## Everything is drawn in code: soft shadows, vertical gradients, rounded shapes.

static var _bold: FontVariation


static func font() -> Font:
	return ThemeDB.fallback_font


static func bold() -> Font:
	if _bold == null:
		_bold = FontVariation.new()
		_bold.base_font = ThemeDB.fallback_font
		_bold.variation_embolden = 0.7
	return _bold


static func round_rect_points(r: Rect2, radius: float, segments: int = 6) -> PackedVector2Array:
	var rad := minf(radius, minf(r.size.x, r.size.y) * 0.5)
	var pts := PackedVector2Array()
	if rad < 1.0:
		pts.append(r.position)
		pts.append(Vector2(r.end.x, r.position.y))
		pts.append(r.end)
		pts.append(Vector2(r.position.x, r.end.y))
		return pts
	var corners := [
		[Vector2(r.end.x - rad, r.position.y + rad), -PI * 0.5],
		[Vector2(r.end.x - rad, r.end.y - rad), 0.0],
		[Vector2(r.position.x + rad, r.end.y - rad), PI * 0.5],
		[Vector2(r.position.x + rad, r.position.y + rad), PI],
	]
	for corner in corners:
		var c: Vector2 = corner[0]
		var start: float = corner[1]
		for i in segments + 1:
			var a := start + (PI * 0.5) * float(i) / float(segments)
			var p := c + Vector2(cos(a), sin(a)) * rad
			# Pill shapes make neighbouring corners meet; skip repeats so triangulation works.
			if pts.is_empty() or pts[pts.size() - 1].distance_to(p) > 0.5:
				pts.append(p)
	if pts.size() > 2 and pts[0].distance_to(pts[pts.size() - 1]) <= 0.5:
		pts.remove_at(pts.size() - 1)
	return pts


## Fills a rounded rectangle with a top-to-bottom gradient.
static func round_rect(ci: CanvasItem, r: Rect2, radius: float, top: Color, bottom: Color = Color(0, 0, 0, 0)) -> void:
	if bottom == Color(0, 0, 0, 0):
		bottom = top
	var pts := round_rect_points(r, radius)
	var cols := PackedColorArray()
	for p in pts:
		var t := clampf((p.y - r.position.y) / maxf(r.size.y, 1.0), 0.0, 1.0)
		cols.append(top.lerp(bottom, t))
	ci.draw_polygon(pts, cols)


static func round_outline(ci: CanvasItem, r: Rect2, radius: float, color: Color, width: float = 2.0, wobble: float = 1.7) -> void:
	var pts := round_rect_points(r, radius)
	if wobble > 0.15 and pts.size() > 2:
		pts = _wobble(pts, wobble, int(r.position.x * 3.0 + r.position.y * 7.0 + r.size.x))
	pts.append(pts[0])
	ci.draw_polyline(pts, color, width, true)


static func _wobble(pts: PackedVector2Array, amount: float, seed: int) -> PackedVector2Array:
	var out := PackedVector2Array()
	for i in pts.size():
		var p: Vector2 = pts[i]
		var jx := (hash01(seed + i * 19) - 0.5) * 2.0 * amount
		var jy := (hash01(seed + i * 47) - 0.5) * 2.0 * amount
		out.append(p + Vector2(jx, jy))
	return out


## Soft uneven watercolor spots. Alpha should already be low on `color`.
static func wash(ci: CanvasItem, r: Rect2, color: Color, seed: int = 1, blobs: int = 5) -> void:
	for i in blobs:
		var c := r.position + Vector2(hash01(seed + i * 3) * r.size.x, hash01(seed + i * 11) * r.size.y)
		var rad := minf(r.size.x, r.size.y) * (0.18 + 0.22 * hash01(seed + i * 5))
		var col := color
		col.a *= 0.55 + 0.45 * hash01(seed + i * 9)
		ci.draw_circle(c, rad, col)


## Sparse paper specks. Cheap enough to draw every frame.
static func paper_grain(ci: CanvasItem, r: Rect2, seed: int = 2, count: int = 40) -> void:
	for i in count:
		var p := r.position + Vector2(hash01(seed + i * 3) * r.size.x, hash01(seed + i * 5) * r.size.y)
		var a := 0.035 + hash01(seed + i * 7) * 0.05
		ci.draw_circle(p, 0.7 + hash01(seed + i) * 1.3, Color(0.22, 0.14, 0.08, a))


## Darkens the corners, like a wash drying toward the edge of the page.
static func vignette(ci: CanvasItem, r: Rect2, strength: float = 0.4) -> void:
	var clear := Color(0.12, 0.07, 0.04, 0.0)
	var dark := Color(0.1, 0.06, 0.03, strength)
	var edge := 120.0
	var top := PackedVector2Array([r.position, Vector2(r.end.x, r.position.y), Vector2(r.end.x, r.position.y + edge), Vector2(r.position.x, r.position.y + edge)])
	ci.draw_polygon(top, PackedColorArray([dark, dark, clear, clear]))
	var bot_y := r.end.y - edge
	var bottom := PackedVector2Array([Vector2(r.position.x, bot_y), Vector2(r.end.x, bot_y), r.end, Vector2(r.position.x, r.end.y)])
	ci.draw_polygon(bottom, PackedColorArray([clear, clear, dark, dark]))
	var left := PackedVector2Array([r.position, Vector2(r.position.x + edge, r.position.y), Vector2(r.position.x + edge, r.end.y), Vector2(r.position.x, r.end.y)])
	ci.draw_polygon(left, PackedColorArray([dark, clear, clear, dark]))
	var right := PackedVector2Array([Vector2(r.end.x - edge, r.position.y), Vector2(r.end.x, r.position.y), r.end, Vector2(r.end.x - edge, r.end.y)])
	ci.draw_polygon(right, PackedColorArray([clear, dark, dark, clear]))


## A soft blurred shadow made of stacked translucent shapes.
static func soft_shadow(ci: CanvasItem, r: Rect2, radius: float, offset: Vector2 = Vector2(0, 10), spread: float = 14.0, strength: float = 0.28) -> void:
	var layers := 6
	for i in layers:
		var t := float(i) / float(layers - 1)
		var grow := spread * (1.0 - t)
		var a := strength * (0.12 + 0.88 * t) / float(layers) * 1.6
		round_rect(ci, Rect2(r.position + offset, r.size).grow(grow), radius + grow, Color(0.09, 0.05, 0.03, a))


## Bevelled panel: shadow, gradient body, light top lip, dark rim.
static func panel(ci: CanvasItem, r: Rect2, radius: float, color: Color, lift: float = 1.0) -> void:
	if lift > 0.0:
		soft_shadow(ci, r, radius, Vector2(0, 6 * lift), 10 * lift, 0.32)
	round_rect(ci, r, radius, color.lightened(0.10), color.darkened(0.10))
	var lip := Rect2(r.position + Vector2(radius * 0.6, 3), Vector2(r.size.x - radius * 1.2, 3))
	if lip.size.x > 4:
		ci.draw_rect(lip, Color(1, 1, 1, 0.22))
	round_outline(ci, r, radius, color.darkened(0.35), 2.0)


static func glow(ci: CanvasItem, c: Vector2, radius: float, color: Color, rings: int = 10) -> void:
	for i in rings:
		var t := float(i) / float(rings)
		var col := color
		col.a = color.a * (t * t) / float(rings) * 2.4
		ci.draw_circle(c, radius * (1.0 - t * 0.85), col)


## Glossy round knob or button.
static func dome(ci: CanvasItem, c: Vector2, radius: float, color: Color) -> void:
	ci.draw_circle(c + Vector2(0, radius * 0.12), radius, color.darkened(0.45))
	ci.draw_circle(c, radius, color.darkened(0.12))
	ci.draw_circle(c - Vector2(radius * 0.08, radius * 0.1), radius * 0.82, color)
	ci.draw_circle(c - Vector2(radius * 0.3, radius * 0.34), radius * 0.28, color.lightened(0.45))


## Brushed metal screw head: a cross slot for Phillips, a six-point star for Torx.
static func screw(ci: CanvasItem, c: Vector2, radius: float, turn: float = 0.0, head: String = "phillips") -> void:
	ci.draw_circle(c + Vector2(1.5, 3.0), radius + 1.5, Color(0.08, 0.05, 0.03, 0.35))
	ci.draw_circle(c, radius, Color("6d6660"))
	var steps := 6
	for i in steps:
		var t := float(i) / float(steps)
		var col := Color("8e8780").lerp(Color("f2ece2"), t)
		ci.draw_circle(c - Vector2(radius, radius) * 0.18 * t, radius * (0.9 - 0.55 * t), col)
	if head == "torx":
		ci.draw_colored_polygon(star_points(c, radius * 0.5, radius * 0.27, 6, turn), Color("3d3631"))
		return
	var a := Vector2(cos(turn + PI * 0.25), sin(turn + PI * 0.25)) * radius * 0.62
	var b := Vector2(-a.y, a.x)
	ci.draw_line(c - a, c + a, Color("3d3631"), maxf(2.0, radius * 0.2), true)
	ci.draw_line(c - b, c + b, Color("3d3631"), maxf(2.0, radius * 0.2), true)


static func star_points(c: Vector2, outer: float, inner: float, points: int, turn: float = 0.0) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in points * 2:
		var a := turn - PI * 0.5 + i * PI / float(points)
		var r := outer if i % 2 == 0 else inner
		pts.append(c + Vector2(cos(a), sin(a)) * r)
	return pts


static func screw_hole(ci: CanvasItem, c: Vector2, radius: float) -> void:
	ci.draw_circle(c, radius, Color(0.1, 0.07, 0.05, 0.55))
	ci.draw_circle(c + Vector2(0, 1.5), radius * 0.62, Color(0.04, 0.03, 0.02, 0.8))


static func dashed_line(ci: CanvasItem, a: Vector2, b: Vector2, color: Color, width: float = 3.0, dash: float = 12.0, gap: float = 9.0, phase: float = 0.0) -> void:
	var length := a.distance_to(b)
	if length < 1.0:
		return
	var dir := (b - a) / length
	var pos := -fposmod(phase, dash + gap)
	while pos < length:
		var s := maxf(pos, 0.0)
		var e := minf(pos + dash, length)
		if e > s:
			ci.draw_line(a + dir * s, a + dir * e, color, width, true)
		pos += dash + gap


static func dashed_round_rect(ci: CanvasItem, r: Rect2, radius: float, color: Color, width: float = 3.0, phase: float = 0.0) -> void:
	var pts := round_rect_points(r, radius, 4)
	pts.append(pts[0])
	var walked := phase
	for i in pts.size() - 1:
		dashed_line(ci, pts[i], pts[i + 1], color, width, 12.0, 9.0, walked)
		walked += pts[i].distance_to(pts[i + 1])


static func arrow_head(ci: CanvasItem, tip: Vector2, dir: Vector2, size: float, color: Color) -> void:
	var d := dir.normalized()
	var n := Vector2(-d.y, d.x)
	ci.draw_colored_polygon(PackedVector2Array([tip, tip - d * size + n * size * 0.6, tip - d * size - n * size * 0.6]), color)


## Draws text centred inside a rectangle.
static func text_center(ci: CanvasItem, r: Rect2, text: String, size: int, color: Color, use_bold: bool = false) -> void:
	var f := bold() if use_bold else font()
	var ascent := f.get_ascent(size)
	var descent := f.get_descent(size)
	var baseline := r.position.y + (r.size.y + ascent - descent) * 0.5
	ci.draw_string(f, Vector2(r.position.x, baseline), text, HORIZONTAL_ALIGNMENT_CENTER, r.size.x, size, color)


static func text_left(ci: CanvasItem, pos: Vector2, text: String, size: int, color: Color, width: float = -1.0, use_bold: bool = false) -> void:
	var f := bold() if use_bold else font()
	ci.draw_string(f, pos, text, HORIZONTAL_ALIGNMENT_LEFT, width, size, color)


## Cheap deterministic noise for scattered details (grain, dust specks).
static func hash01(seed_value: int) -> float:
	var x := (seed_value * 1103515245 + 12345) & 0x7fffffff
	x = (x ^ (x >> 13)) * 1274126177 & 0x7fffffff
	return float(x % 10000) / 10000.0
