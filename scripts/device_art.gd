extends RefCounted

## Draws a gadget on the bench. Every kind shares a chunky housing so the corner
## screws always sit on it; the face details tell the gadgets apart.

const Paint = preload("res://scripts/paint.gd")
const KINDS := ["handheld", "headset", "capture", "mic", "stick", "gamepad", "keypad", "speaker"]
const BOARD := Color("2f5d50")
const RADIUS := 44.0
## Screw bosses in the 500x380 art space. The bench scales that art onto device_body,
## and layout.json hit areas sit on the scaled bosses.
const ART_SIZE := Vector2(500, 380)
const SCREW_SPOTS := {
	"s0": Vector2(22, 22), "s1": Vector2(478, 22), "s2": Vector2(22, 342), "s3": Vector2(478, 342),
	"s4": Vector2(250, 22), "s5": Vector2(250, 342), "s6": Vector2(22, 182), "s7": Vector2(478, 182),
}


static func draw(ci: CanvasItem, device: Dictionary, body: Rect2, opened: bool, powered: bool, t: float = 0.0) -> void:
	var scale := Vector2(body.size.x / ART_SIZE.x, body.size.y / ART_SIZE.y)
	if scale.distance_to(Vector2.ONE) > 0.02:
		ci.draw_set_transform(body.position, 0.0, scale)
		_draw_native(ci, device, Rect2(Vector2.ZERO, ART_SIZE), opened, powered, t)
		ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	else:
		_draw_native(ci, device, body, opened, powered, t)


static func _draw_native(ci: CanvasItem, device: Dictionary, body: Rect2, opened: bool, powered: bool, t: float = 0.0) -> void:
	var palette: Dictionary = device.get("palette", {})
	var body_color := _color(palette, "body", "c4894f")
	var accent := _color(palette, "accent", "f2cc8f")
	var screen := _color(palette, "screen", "2f3d4c")

	Paint.soft_shadow(ci, body, RADIUS, Vector2(6, 18), 22.0, 0.5)
	if str(device.get("kind", "")) == "gamepad" and not opened:
		_grips(ci, body, body_color)
	# Side wall gives the housing some thickness.
	Paint.round_rect(ci, Rect2(body.position + Vector2(0, 12), body.size), RADIUS, body_color.darkened(0.38), body_color.darkened(0.5))
	if opened:
		_open_housing(ci, body, body_color, t)
		return
	Paint.round_rect(ci, body, RADIUS, body_color.lightened(0.14), body_color.darkened(0.08))
	Paint.round_outline(ci, body.grow(-6), RADIUS - 6, Color(1, 1, 1, 0.16), 2.0)
	Paint.round_outline(ci, body, RADIUS, body_color.darkened(0.42), 2.5)
	_screw_bosses(ci, body, body_color, device.get("screws", []))
	match str(device.get("kind", "")):
		"headset":
			_headset(ci, body, body_color, accent, screen, powered, t)
		"capture":
			_capture(ci, body, body_color, accent, screen, powered, t)
		"mic":
			_mic(ci, body, body_color, accent, screen, powered, t)
		"stick":
			_stick(ci, body, body_color, accent, screen, powered, t)
		"gamepad":
			_gamepad(ci, body, body_color, accent, screen, powered, t)
		"keypad":
			_keypad(ci, body, body_color, accent, screen, powered, t)
		"speaker":
			_speaker(ci, body, body_color, accent, screen, powered, t)
		"toaster":
			_toaster(ci, body, body_color, accent, powered)
		_:
			if str(device.get("art", "")) == "brick":
				_brick(ci, body, body_color, accent, screen, powered, t)
			else:
				_handheld(ci, body, body_color, accent, screen, powered, t)
	_status_led(ci, body.position + Vector2(136, 24), powered, t)
	for sticker in device.get("_stickers", []):
		if sticker is Dictionary:
			var at := body.position + Vector2(float(sticker.get("x", 0.5)) * body.size.x, float(sticker.get("y", 0.5)) * body.size.y)
			draw_sticker(ci, at, str(sticker.get("shape", "star")), 34.0)


## A copy of the device wearing its polish: new body paint and stickers.
static func with_look(device: Dictionary, look: Dictionary) -> Dictionary:
	if look.is_empty():
		return device
	var out := device.duplicate(true)
	var paint := str(look.get("paint", ""))
	if Color.html_is_valid(paint):
		var palette: Dictionary = out.get("palette", {})
		palette["body"] = paint
		out["palette"] = palette
	out["_stickers"] = look.get("stickers", [])
	return out


const STICKER_COLORS := {
	"star": "f2b950", "heart": "e07a5f", "leaf": "7fae6b", "moon": "a9b8e0", "flower": "c9869a", "bolt": "f8d77c",
}


## A little vinyl sticker with a white border, drawn from shapes.
static func draw_sticker(ci: CanvasItem, c: Vector2, shape: String, size: float) -> void:
	var col := Color.html(str(STICKER_COLORS.get(shape, "f2b950")))
	var s := size / 34.0
	ci.draw_circle(c + Vector2(2, 3) * s, size * 0.62, Color(0, 0, 0, 0.18))
	ci.draw_circle(c, size * 0.62, Color("fffaf0"))
	match shape:
		"heart":
			ci.draw_circle(c + Vector2(-7, -4) * s, 9 * s, col)
			ci.draw_circle(c + Vector2(7, -4) * s, 9 * s, col)
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-15.5, -1) * s, c + Vector2(15.5, -1) * s, c + Vector2(0, 15) * s]), col)
		"leaf":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-14, 10) * s, c + Vector2(-8, -8) * s, c + Vector2(12, -14) * s, c + Vector2(8, 6) * s]), col)
			ci.draw_line(c + Vector2(-12, 10) * s, c + Vector2(8, -10) * s, col.darkened(0.35), 2.0 * s)
		"moon":
			ci.draw_circle(c, 15 * s, col)
			ci.draw_circle(c + Vector2(7, -5) * s, 13 * s, Color("fffaf0"))
		"flower":
			for i in 5:
				var a := i * TAU / 5.0
				ci.draw_circle(c + Vector2(cos(a), sin(a)) * 9 * s, 7 * s, col)
			ci.draw_circle(c, 6 * s, Color("f8d77c"))
		"bolt":
			ci.draw_colored_polygon(PackedVector2Array([c + Vector2(4, -17) * s, c + Vector2(-10, 3) * s, c + Vector2(-1, 3) * s, c + Vector2(-5, 17) * s, c + Vector2(10, -4) * s, c + Vector2(1, -4) * s]), col.darkened(0.1))
		_:
			ci.draw_colored_polygon(Paint.star_points(c, 16 * s, 7 * s, 5), col)


## A small framed thumbnail for menus. Draws the full-size art scaled down.
static func draw_thumb(ci: CanvasItem, device: Dictionary, area: Rect2, powered: bool, t: float = 0.0) -> void:
	var full := Vector2(500, 380)
	var scale := minf(area.size.x / (full.x + 70.0), area.size.y / (full.y + 70.0))
	var origin := area.position + (area.size - full * scale) * 0.5
	ci.draw_set_transform(origin, 0.0, Vector2(scale, scale))
	draw(ci, device, Rect2(Vector2.ZERO, full), false, powered, t)
	var heads: Dictionary = device.get("screw_heads", {})
	for id in device.get("screws", []):
		if SCREW_SPOTS.has(str(id)):
			var head := str(heads.get(str(id), device.get("screw_head", "phillips")))
			Paint.screw(ci, SCREW_SPOTS[str(id)], 20, 0.4, head)
	ci.draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


static func _open_housing(ci: CanvasItem, body: Rect2, body_color: Color, t: float) -> void:
	Paint.round_rect(ci, body, RADIUS, body_color.darkened(0.12), body_color.darkened(0.3))
	Paint.round_outline(ci, body, RADIUS, body_color.darkened(0.48), 2.5)
	var cavity := Rect2(body.position + Vector2(30, 52), body.size - Vector2(60, 80))
	Paint.round_rect(ci, cavity.grow(4), 26, Color(0, 0, 0, 0.35))
	Paint.round_rect(ci, cavity, 22, BOARD.lightened(0.05), BOARD.darkened(0.25))
	# Copper traces and solder points on the board.
	var trace := Color("c9a25b", 0.55)
	for i in 7:
		var y := cavity.position.y + 22 + i * (cavity.size.y - 40) / 6.0
		var x0 := cavity.position.x + 16 + Paint.hash01(i * 7) * 60
		var x1 := cavity.end.x - 16 - Paint.hash01(i * 13) * 60
		var bend := cavity.position.x + cavity.size.x * (0.3 + 0.4 * Paint.hash01(i * 31))
		ci.draw_polyline(PackedVector2Array([Vector2(x0, y), Vector2(bend, y), Vector2(bend + 14, y + 12), Vector2(x1, y + 12)]), trace, 2.0, true)
		ci.draw_circle(Vector2(x0, y), 4, Color("e3c27a"))
		ci.draw_circle(Vector2(x1, y + 12), 4, Color("e3c27a"))
	# The lifted lid, tipped back on its hinge.
	var lid_top := body.position.y - 44
	var lid := PackedVector2Array([
		Vector2(body.position.x + 70, lid_top), Vector2(body.end.x - 70, lid_top),
		Vector2(body.end.x - 30, body.position.y + 14), Vector2(body.position.x + 30, body.position.y + 14),
	])
	var lid_cols := PackedColorArray([
		body_color.lightened(0.2), body_color.lightened(0.2), body_color.darkened(0.05), body_color.darkened(0.05),
	])
	ci.draw_polygon(lid, lid_cols)
	var rim := lid.duplicate()
	rim.append(lid[0])
	ci.draw_polyline(rim, body_color.darkened(0.45), 2.5, true)
	ci.draw_line(Vector2(body.position.x + 110, lid_top + 12), Vector2(body.end.x - 110, lid_top + 12), Color(1, 1, 1, 0.22), 3.0)


static func _screw_bosses(ci: CanvasItem, body: Rect2, body_color: Color, screws: Array) -> void:
	for id in screws:
		if not SCREW_SPOTS.has(str(id)):
			continue
		var c: Vector2 = body.position + SCREW_SPOTS[str(id)]
		ci.draw_circle(c + Vector2(0, 2), 25, body_color.darkened(0.3))
		ci.draw_circle(c, 24, body_color.darkened(0.12))


static func _status_led(ci: CanvasItem, c: Vector2, powered: bool, t: float) -> void:
	if powered:
		Paint.glow(ci, c, 26, Color(0.55, 1.0, 0.6, 0.9))
		ci.draw_circle(c, 7, Color("b8ffbf"))
	else:
		ci.draw_circle(c, 7, Color("4a2a24"))
		ci.draw_circle(c - Vector2(2, 2), 2.5, Color(1, 1, 1, 0.2))


static func _glass(ci: CanvasItem, r: Rect2, radius: float, screen: Color, accent: Color, powered: bool, t: float) -> void:
	Paint.round_rect(ci, r.grow(8), radius + 6, Color(0.08, 0.06, 0.05, 0.9))
	if powered:
		Paint.round_rect(ci, r, radius, accent.lightened(0.35), accent.darkened(0.05))
		var scan := fposmod(t * 60.0, r.size.y)
		ci.draw_rect(Rect2(r.position.x + 6, r.position.y + scan, r.size.x - 12, 3), Color(1, 1, 1, 0.18))
	else:
		Paint.round_rect(ci, r, radius, screen.lightened(0.08), screen.darkened(0.35))
	# Diagonal glare.
	var glare := PackedVector2Array([
		r.position + Vector2(r.size.x * 0.12, 6), r.position + Vector2(r.size.x * 0.42, 6),
		r.position + Vector2(r.size.x * 0.22, r.size.y - 6), r.position + Vector2(r.size.x * 0.02, r.size.y - 6),
	])
	ci.draw_colored_polygon(glare, Color(1, 1, 1, 0.07 if not powered else 0.16))


static func _happy_face(ci: CanvasItem, c: Vector2, size: float, color: Color, t: float) -> void:
	var blink := fposmod(t, 3.2) > 3.05
	var eye_h := 2.0 if blink else size * 0.16
	ci.draw_rect(Rect2(c + Vector2(-size * 0.42, -size * 0.25 - eye_h * 0.5), Vector2(size * 0.14, eye_h)), color)
	ci.draw_rect(Rect2(c + Vector2(size * 0.28, -size * 0.25 - eye_h * 0.5), Vector2(size * 0.14, eye_h)), color)
	ci.draw_arc(c + Vector2(0, size * 0.02), size * 0.34, 0.35, PI - 0.35, 16, color, maxf(3.0, size * 0.08), true)


## A rounded pocket console: wide window, stacked buttons, card at the bottom.
static func _brick(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var shell := Rect2(body.position + Vector2(60, 80), Vector2(380, 200))
	Paint.round_rect(ci, shell, 48, body_color.lightened(0.08), body_color.darkened(0.1))
	Paint.round_outline(ci, shell, 48, Color("3a2a22"), 3.0, 1.6)
	var glass := Rect2(shell.position + Vector2(28, 22), Vector2(168, 78))
	_glass(ci, glass, 14, screen, Color("6e9454"), powered, t)
	var sp := shell.position + Vector2(214, 48)
	for i in 5:
		ci.draw_circle(sp + Vector2(float(i) * 22, 0), 4.0, Color("3a2a22"))
	var dp := shell.position + Vector2(64, 148)
	var arm := Color("3c3834")
	ci.draw_rect(Rect2(dp - Vector2(26, 9), Vector2(52, 18)), arm)
	ci.draw_rect(Rect2(dp - Vector2(9, 26), Vector2(18, 52)), arm)
	ci.draw_circle(dp, 6, arm.lightened(0.1))
	Paint.dome(ci, shell.position + Vector2(300, 108), 16, Color("e07a5f"))
	Paint.dome(ci, shell.position + Vector2(300, 152), 16, accent)
	var card := Rect2(shell.position + Vector2(140, shell.size.y - 6), Vector2(100, 18))
	Paint.round_rect(ci, card, 4, Color("d9c7a6"), Color("c4b08e"))
	Paint.round_outline(ci, card, 4, Color("3a2a22"), 1.5, 1.0)


static func _handheld(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var glass := Rect2(body.position + Vector2(78, 58), Vector2(body.size.x - 156, 168))
	_glass(ci, glass, 14, screen, accent, powered, t)
	if powered:
		_happy_face(ci, glass.get_center(), 96, screen.darkened(0.2), t)
	# D-pad.
	var dp := body.position + Vector2(118, 290)
	var arm := body_color.darkened(0.55)
	ci.draw_rect(Rect2(dp - Vector2(36, 12), Vector2(72, 24)).grow(2), arm.darkened(0.2))
	ci.draw_rect(Rect2(dp - Vector2(12, 36), Vector2(24, 72)).grow(2), arm.darkened(0.2))
	ci.draw_rect(Rect2(dp - Vector2(36, 12), Vector2(72, 24)), arm)
	ci.draw_rect(Rect2(dp - Vector2(12, 36), Vector2(24, 72)), arm)
	ci.draw_circle(dp, 7, arm.lightened(0.12))
	Paint.dome(ci, body.position + Vector2(352, 302), 22, accent)
	Paint.dome(ci, body.position + Vector2(400, 268), 22, accent.darkened(0.15))
	# Speaker slots.
	for i in 4:
		var x := body.position.x + 214 + i * 18
		ci.draw_line(Vector2(x, body.position.y + 280), Vector2(x, body.position.y + 316), body_color.darkened(0.4), 5.0, true)


static func _headset(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var mid := body.position + Vector2(body.size.x * 0.5, 226)
	ci.draw_arc(mid, 150, PI * 1.08, PI * 1.92, 40, body_color.darkened(0.4), 34.0, true)
	ci.draw_arc(mid, 150, PI * 1.08, PI * 1.92, 40, accent.darkened(0.1), 22.0, true)
	ci.draw_arc(mid + Vector2(0, -3), 150, PI * 1.2, PI * 1.8, 30, Color(1, 1, 1, 0.25), 4.0, true)
	for side in [-1.0, 1.0]:
		var c := body.position + Vector2(body.size.x * 0.5 + side * 128, 218)
		ci.draw_circle(c + Vector2(0, 6), 92, body_color.darkened(0.45))
		ci.draw_circle(c, 92, accent.darkened(0.05))
		ci.draw_circle(c, 70, body_color.darkened(0.15))
		ci.draw_circle(c, 52, screen)
		var ring := Color(accent.r, accent.g, accent.b, 0.9) if powered else screen.lightened(0.15)
		ci.draw_arc(c, 40, 0, TAU, 40, ring, 5.0, true)
		if powered:
			Paint.glow(ci, c, 60, Color(accent.r, accent.g, accent.b, 0.55))
			var bars := 5
			for i in bars:
				var h := 10.0 + 18.0 * absf(sin(t * 6.0 + i * 1.3 + side))
				ci.draw_rect(Rect2(c + Vector2(-22 + i * 10, -h * 0.5), Vector2(6, h)), accent.lightened(0.3))
		ci.draw_circle(c - Vector2(30, 34), 12, Color(1, 1, 1, 0.12))


static func _capture(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var face := Rect2(body.position + Vector2(64, 70), Vector2(body.size.x - 128, 190))
	Paint.round_rect(ci, face, 26, body_color.darkened(0.2), body_color.darkened(0.32))
	# Glowing light strip across the front.
	var strip := Rect2(face.position + Vector2(28, 30), Vector2(face.size.x - 56, 20))
	if powered:
		var pulse := 0.6 + 0.4 * sin(t * 3.0)
		Paint.round_rect(ci, strip, 10, accent.lightened(0.3 * pulse), accent)
		Paint.glow(ci, strip.get_center(), 120, Color(accent.r, accent.g, accent.b, 0.35))
	else:
		Paint.round_rect(ci, strip, 10, screen.lightened(0.1), screen)
	# Ports.
	for i in 3:
		var port := Rect2(face.position + Vector2(40 + i * 104, 96), Vector2(76, 40))
		Paint.round_rect(ci, port, 8, Color("1c1612"), Color("2c241e"))
		ci.draw_rect(Rect2(port.position + Vector2(14, 14), Vector2(port.size.x - 28, 10)), Color("8e8780"))
	# Vents.
	for i in 9:
		var x := face.position.x + 46 + i * 30
		ci.draw_line(Vector2(x, face.end.y - 36), Vector2(x, face.end.y - 18), body_color.darkened(0.5), 6.0, true)
	Paint.dome(ci, body.position + Vector2(body.size.x * 0.5 + 110, 300), 20, accent)


static func _mic(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var c := body.position + Vector2(body.size.x * 0.5, 176)
	ci.draw_circle(c + Vector2(0, 8), 118, body_color.darkened(0.45))
	ci.draw_circle(c, 118, accent.darkened(0.08))
	ci.draw_circle(c, 100, screen)
	# Mesh grille.
	for row in range(-5, 6):
		for col in range(-5, 6):
			var p := c + Vector2(col * 17 + (8 if row % 2 != 0 else 0), row * 17)
			if p.distance_to(c) < 90:
				ci.draw_circle(p, 4.2, screen.lightened(0.28))
	if powered:
		var level := 0.5 + 0.5 * sin(t * 5.0)
		ci.draw_arc(c, 108, -PI * 0.5, -PI * 0.5 + TAU * (0.35 + 0.5 * level), 48, Color("b8ffbf"), 7.0, true)
	ci.draw_circle(c - Vector2(40, 46), 18, Color(1, 1, 1, 0.1))
	Paint.dome(ci, body.position + Vector2(108, 306), 24, accent)
	Paint.dome(ci, body.position + Vector2(body.size.x - 108, 306), 24, Color("d9534f") if not powered else Color("6ccf7a"))


static func _stick(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var plate := Rect2(body.position + Vector2(52, 66), Vector2(body.size.x - 104, 250))
	Paint.round_rect(ci, plate, 30, screen.lightened(0.12), screen)
	ci.draw_line(plate.position + Vector2(30, 14), Vector2(plate.end.x - 30, plate.position.y + 14), Color(1, 1, 1, 0.08), 4.0)
	# Lever.
	var base := plate.position + Vector2(118, 150)
	var sway := sin(t * 2.0) * 6.0 if powered else 0.0
	var ball := base + Vector2(sway, -98)
	ci.draw_circle(base + Vector2(0, 6), 40, Color(0, 0, 0, 0.35))
	ci.draw_circle(base, 36, body_color.darkened(0.35))
	ci.draw_line(base, ball, Color("cfc8be"), 14.0, true)
	ci.draw_line(base + Vector2(-3, 0), ball + Vector2(-3, 0), Color(1, 1, 1, 0.35), 3.0, true)
	Paint.dome(ci, ball, 40, accent)
	# Six buttons in two arched rows.
	for row in 2:
		for col in 3:
			var p := plate.position + Vector2(232 + col * 58, 90 + row * 66 - col * 10)
			var col_color := accent if (row + col) % 2 == 0 else body_color.lightened(0.15)
			if powered and int(t * 4.0) % 6 == row * 3 + col:
				Paint.glow(ci, p, 40, Color(1, 0.95, 0.7, 0.8))
			Paint.dome(ci, p, 22, col_color)


static func _gamepad(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var dp := body.position + Vector2(120, 150)
	var arm := screen.lightened(0.05)
	ci.draw_circle(dp, 58, body_color.darkened(0.16))
	ci.draw_rect(Rect2(dp - Vector2(40, 13), Vector2(80, 26)), arm)
	ci.draw_rect(Rect2(dp - Vector2(13, 40), Vector2(26, 80)), arm)
	var fb := body.position + Vector2(body.size.x - 120, 150)
	ci.draw_circle(fb, 66, body_color.darkened(0.16))
	var colors := [accent, Color("9cc5a1"), Color("e6a39a"), Color("a9b8e0")]
	var offs := [Vector2(0, -34), Vector2(34, 0), Vector2(0, 34), Vector2(-34, 0)]
	for i in 4:
		var p: Vector2 = fb + offs[i]
		if powered and int(t * 3.0) % 4 == i:
			Paint.glow(ci, p, 34, Color(1, 0.95, 0.75, 0.8))
		Paint.dome(ci, p, 17, colors[i])
	for side in [-1.0, 1.0]:
		var s := body.position + Vector2(body.size.x * 0.5 + side * 70, 262)
		ci.draw_circle(s, 34, Color(0, 0, 0, 0.3))
		Paint.dome(ci, s, 28, screen.lightened(0.2))
	var light := Rect2(body.position + Vector2(body.size.x * 0.5 - 40, 74), Vector2(80, 18))
	if powered:
		Paint.round_rect(ci, light, 9, accent.lightened(0.4), accent)
		Paint.glow(ci, light.get_center(), 60, Color(accent.r, accent.g, accent.b, 0.5))
	else:
		Paint.round_rect(ci, light, 9, screen.lightened(0.1), screen)


static func _keypad(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var deck := Rect2(body.position + Vector2(60, 70), Vector2(body.size.x - 120, 240))
	Paint.round_rect(ci, deck, 24, screen.lightened(0.1), screen)
	var glow_cols := [Color("f2b950"), Color("e07a5f"), Color("9cc5a1"), Color("a9b8e0"), Color("c9869a")]
	for row in 4:
		for col in 6:
			var key := Rect2(deck.position + Vector2(22 + col * 52, 20 + row * 54), Vector2(44, 44))
			if row == 3 and col > 0 and col < 5:
				if col != 1:
					continue
				key.size.x = 44 + 52 * 3
			var cap := accent if (row + col) % 3 != 0 else body_color.lightened(0.2)
			if powered:
				var lit: Color = glow_cols[(row * 6 + col + int(t * 3.0)) % glow_cols.size()]
				Paint.glow(ci, key.get_center(), 34, Color(lit.r, lit.g, lit.b, 0.35))
			Paint.round_rect(ci, Rect2(key.position + Vector2(0, 5), key.size), 9, cap.darkened(0.45))
			Paint.round_rect(ci, key, 9, cap.lightened(0.1), cap.darkened(0.08))
			ci.draw_line(key.position + Vector2(8, 7), key.position + Vector2(key.size.x - 10, 7), Color(1, 1, 1, 0.35), 2.0)


static func _speaker(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, screen: Color, powered: bool, t: float) -> void:
	var c := body.position + Vector2(body.size.x * 0.5, 186)
	var beat := 0.5 + 0.5 * sin(t * 4.0) if powered else 0.0
	ci.draw_circle(c + Vector2(0, 8), 132, body_color.darkened(0.45))
	ci.draw_circle(c, 132, accent.darkened(0.06))
	ci.draw_circle(c, 112 + 4 * beat, screen)
	for ring in 4:
		ci.draw_arc(c, 30 + ring * 22, 0, TAU, 48, screen.lightened(0.18), 3.0, true)
	ci.draw_circle(c, 26 + 3 * beat, body_color.darkened(0.2))
	ci.draw_circle(c - Vector2(8, 8), 8, Color(1, 1, 1, 0.18))
	if powered:
		ci.draw_arc(c, 122, 0, TAU, 64, Color(accent.r, accent.g, accent.b, 0.5 + 0.4 * beat), 6.0, true)
		Paint.glow(ci, c, 150, Color(accent.r, accent.g, accent.b, 0.2 * beat))
	Paint.dome(ci, body.position + Vector2(96, 320), 18, accent)
	Paint.dome(ci, body.position + Vector2(body.size.x - 96, 320), 18, accent.darkened(0.15))


## A small chrome toaster for the job card. The repair itself uses the 3D model.
static func _toaster(ci: CanvasItem, body: Rect2, body_color: Color, accent: Color, powered: bool) -> void:
	var chrome := body_color.lightened(0.16)
	var shell := Rect2(body.position + Vector2(90, 48), Vector2(body.size.x - 180, body.size.y - 90))
	Paint.round_rect(ci, shell, 28, chrome, body_color.darkened(0.28))
	Paint.round_outline(ci, shell, 28, Color("2a2420"), 4.0)
	for i in 2:
		var slot := Rect2(shell.position + Vector2(28 + i * (shell.size.x * 0.46), 22), Vector2(shell.size.x * 0.38, 16))
		Paint.round_rect(ci, slot, 6, Color("2a2420"), Color("1a1612"))
	var lever := Rect2(shell.position + Vector2(-26, shell.size.y * 0.28), Vector2(22, shell.size.y * 0.42))
	Paint.round_rect(ci, lever, 8, accent, accent.darkened(0.35))
	var knob := shell.position + Vector2(shell.size.x + 16, shell.size.y * 0.72)
	ci.draw_circle(knob, 16, accent.darkened(0.15))
	ci.draw_circle(knob, 7, Color("f6ebd7"))
	if powered:
		Paint.glow(ci, shell.get_center(), 90, Color(1, 0.72, 0.4, 0.4))


## Handles that peek out from under the housing.
static func _grips(ci: CanvasItem, body: Rect2, body_color: Color) -> void:
	for side in [-1.0, 1.0]:
		var g := body.position + Vector2(body.size.x * 0.5 + side * 160, body.size.y - 10)
		ci.draw_circle(g + Vector2(0, 14), 64, body_color.darkened(0.5))
		ci.draw_circle(g, 64, body_color.darkened(0.2))


## Kept for older callers: an eight-sided chunky panel.
static func _chunk(ci: CanvasItem, r: Rect2, cut: float, color: Color) -> void:
	Paint.round_rect(ci, r, cut, color.lightened(0.06), color.darkened(0.06))
	Paint.round_outline(ci, r, cut, color.darkened(0.28), 2.0)


static func _color(palette: Dictionary, key: String, fallback: String) -> Color:
	return Color.html(str(palette.get(key, fallback)))
