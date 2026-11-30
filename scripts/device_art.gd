extends RefCounted

const KINDS := ["handheld", "headset", "capture", "mic", "stick", "gamepad"]


static func draw(ci: CanvasItem, device: Dictionary, body: Rect2, opened: bool, powered: bool) -> void:
	var palette: Dictionary = device.get("palette", {})
	var body_color := _color(palette, "body", "c4894f")
	var accent := _color(palette, "accent", "f2cc8f")
	var screen := _color(palette, "screen", "2f3d4c")
	var shadow := Rect2(body.position + Vector2(10, body.size.y - 18), Vector2(body.size.x - 8, 22))
	ci.draw_colored_polygon(_ellipse(shadow, 8), Color(0.2, 0.12, 0.08, 0.28))
	if opened:
		_chunk(ci, body, 26, body_color.darkened(0.22))
		var cavity := Rect2(body.position + Vector2(30, 48), body.size - Vector2(60, 74))
		_chunk(ci, cavity, 14, Color("241c16"))
		var lid := Rect2(body.position + Vector2(40, -6), Vector2(body.size.x - 80, 52))
		_chunk(ci, lid, 14, body_color.lightened(0.08))
		return
	match str(device.get("kind", "")):
		"headset":
			_headset(ci, body, body_color, accent, screen)
		"capture":
			_capture(ci, body, body_color, accent, screen)
		"mic":
			_mic(ci, body, body_color, accent, screen)
		"stick":
			_stick(ci, body, body_color, accent, screen)
		"gamepad":
			_gamepad(ci, body, body_color, accent, screen)
		_:
			_handheld(ci, body, body_color, accent, screen)
	if powered:
		_face(ci, body, accent)


static func _handheld(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color) -> void:
	_chunk(ci, body, 28, body_color)
	var glass := Rect2(body.position + Vector2(36, 32), Vector2(body.size.x - 72, body.size.y * 0.46))
	_chunk(ci, glass, 12, screen)
	var dial_c := body.position + Vector2(body.size.x * 0.72, body.size.y * 0.78)
	ci.draw_circle(dial_c, 22, accent)
	ci.draw_circle(dial_c, 8, body_color.darkened(0.3))
	ci.draw_circle(body.position + Vector2(body.size.x * 0.28, body.size.y * 0.78), 12, accent.darkened(0.05))


static func _headset(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color) -> void:
	var mid := body.position + Vector2(body.size.x * 0.5, body.size.y * 0.42)
	ci.draw_arc(mid, body.size.x * 0.28, PI, TAU, 24, body_color, 28.0, true)
	var left := body.position + Vector2(body.size.x * 0.24, body.size.y * 0.62)
	var right := body.position + Vector2(body.size.x * 0.76, body.size.y * 0.62)
	ci.draw_circle(left, 48, body_color)
	ci.draw_circle(right, 48, body_color)
	ci.draw_circle(left, 28, accent)
	ci.draw_circle(right, 28, screen.lightened(0.2))


static func _capture(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color) -> void:
	var brick := Rect2(body.position + Vector2(30, body.size.y * 0.32), Vector2(body.size.x - 60, body.size.y * 0.36))
	_chunk(ci, brick, 16, body_color)
	ci.draw_circle(brick.position + Vector2(42, brick.size.y * 0.5), 16, screen)
	ci.draw_circle(brick.position + Vector2(brick.size.x - 42, brick.size.y * 0.5), 16, screen)
	_chunk(ci, Rect2(brick.position + Vector2(brick.size.x * 0.38, 16), Vector2(70, 18)), 6, accent)


static func _mic(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color) -> void:
	var stand := Rect2(body.position + Vector2(body.size.x * 0.42, body.size.y * 0.48), Vector2(body.size.x * 0.16, body.size.y * 0.34))
	_chunk(ci, stand, 8, body_color.darkened(0.15))
	var foot := Rect2(body.position + Vector2(body.size.x * 0.28, body.size.y * 0.78), Vector2(body.size.x * 0.44, 24))
	_chunk(ci, foot, 8, body_color.darkened(0.2))
	var cap_c := body.position + Vector2(body.size.x * 0.5, body.size.y * 0.34)
	ci.draw_circle(cap_c, 46, body_color)
	ci.draw_circle(cap_c + Vector2(0, 8), 30, accent)
	ci.draw_circle(cap_c + Vector2(0, 8), 12, screen)


static func _stick(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color) -> void:
	var base := Rect2(body.position + Vector2(50, body.size.y * 0.48), Vector2(body.size.x - 100, body.size.y * 0.38))
	_chunk(ci, base, 20, body_color)
	var top := body.position + Vector2(body.size.x * 0.42, body.size.y * 0.28)
	ci.draw_line(base.position + Vector2(base.size.x * 0.38, 8), top, body_color.darkened(0.1), 18.0, true)
	ci.draw_circle(top, 28, accent)
	ci.draw_circle(base.position + Vector2(base.size.x * 0.72, base.size.y * 0.45), 16, screen.lightened(0.15))
	ci.draw_circle(base.position + Vector2(base.size.x * 0.84, base.size.y * 0.62), 12, accent.darkened(0.08))


static func _gamepad(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color) -> void:
	_chunk(ci, body, 46, body_color)
	ci.draw_circle(body.position + Vector2(body.size.x * 0.28, body.size.y * 0.48), 36, accent)
	ci.draw_circle(body.position + Vector2(body.size.x * 0.72, body.size.y * 0.48), 28, screen.lightened(0.25))
	var pill := Rect2(body.position + Vector2(body.size.x * 0.38, body.size.y * 0.22), Vector2(body.size.x * 0.24, 22))
	_chunk(ci, pill, 10, accent.darkened(0.08))


static func _face(ci: CanvasItem, body: Rect2, accent: Color) -> void:
	var c := body.position + Vector2(body.size.x * 0.5, body.size.y * 0.42)
	ci.draw_circle(c, 42, Color(accent.r, accent.g, accent.b, 0.35))
	ci.draw_circle(c + Vector2(-16, -6), 5, accent)
	ci.draw_circle(c + Vector2(16, -6), 5, accent)
	ci.draw_arc(c + Vector2(0, 6), 16, 0.25, PI - 0.25, 12, accent, 3.0, true)


static func _chunk(ci: CanvasItem, r: Rect2, cut: float, color: Color) -> void:
	var c := minf(cut, minf(r.size.x, r.size.y) * 0.4)
	if c < 1.0 or r.size.x < 2.0 or r.size.y < 2.0:
		ci.draw_rect(r, color)
		return
	var x := r.position.x
	var y := r.position.y
	var w := r.size.x
	var h := r.size.y
	var pts := PackedVector2Array([
		Vector2(x + c, y), Vector2(x + w - c, y),
		Vector2(x + w, y + c), Vector2(x + w, y + h - c),
		Vector2(x + w - c, y + h), Vector2(x + c, y + h),
		Vector2(x, y + h - c), Vector2(x, y + c),
	])
	ci.draw_colored_polygon(pts, color)
	var rim := pts.duplicate()
	rim.append(pts[0])
	ci.draw_polyline(rim, color.darkened(0.28), 3.0, true)


static func _ellipse(r: Rect2, steps: int) -> PackedVector2Array:
	var pts := PackedVector2Array()
	var c := r.get_center()
	for i in steps:
		var a := TAU * float(i) / float(steps)
		pts.append(c + Vector2(cos(a) * r.size.x * 0.5, sin(a) * r.size.y * 0.5))
	return pts


static func _color(palette: Dictionary, key: String, fallback: String) -> Color:
	return Color.html(str(palette.get(key, fallback)))
