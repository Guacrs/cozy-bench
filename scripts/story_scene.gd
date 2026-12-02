extends Control

## A tiny animated scene of a fixed gadget back with its owner. Everything is
## drawn from shapes, so no image files ship with the game. The place, time of
## day and little effects come from the owner's "scene" block in the device JSON.

const Paint = preload("res://scripts/paint.gd")
const DeviceArt = preload("res://scripts/device_art.gd")

const PLACES := ["room", "bus", "studio", "cafe", "porch", "garden"]
const TIMES := ["day", "dusk", "night"]
const FX := ["sparkles", "rain", "hearts", "notes", "stars", "leaves"]
const SKIN := [Color("f4d6b8"), Color("e8bb93"), Color("c98e66"), Color("a86f4c"), Color("7a4e34")]
const HAIR := [Color("3a2e26"), Color("6b4a32"), Color("c98a2b"), Color("2b2b33"), Color("9a5b3a")]

var device: Dictionary = {}
var t := 0.0


func _ready() -> void:
	mouse_filter = MOUSE_FILTER_IGNORE
	clip_contents = true


func _process(delta: float) -> void:
	if is_visible_in_tree():
		t += delta
		queue_redraw()


func _draw() -> void:
	draw_scene(self, Rect2(Vector2.ZERO, size), device, t)


static func owner_of(device: Dictionary) -> Dictionary:
	var owner = device.get("owner", {})
	return owner if owner is Dictionary else {}


static func is_walter(owner: Dictionary) -> bool:
	var look = owner.get("look", null)
	return look is Dictionary and str(look.get("who", "")) == "walter"


static func draw_scene(ci: CanvasItem, r: Rect2, device: Dictionary, t: float) -> void:
	var owner := owner_of(device)
	if is_walter(owner):
		draw_walter(ci, r, t, true)
		draw_name_tag(ci, Vector2(r.get_center().x, r.end.y - 6), str(owner.get("name", "Walter")))
		return
	var scene: Dictionary = owner.get("scene", {}) if owner.get("scene", {}) is Dictionary else {}
	var place := str(scene.get("place", "room"))
	var time := str(scene.get("time", "day"))
	var fx := str(scene.get("fx", "sparkles"))
	var sky := _sky(time)
	Paint.round_rect(ci, r, 18, sky[0], sky[1])
	match place:
		"bus":
			_bus(ci, r, time, t)
		"studio":
			_studio(ci, r, time, t)
		"cafe":
			_cafe(ci, r, time, t)
		"porch":
			_porch(ci, r, time, t)
		"garden":
			_garden(ci, r, time, t)
		_:
			_room(ci, r, time, fx, t)
	var floor_y := r.end.y - 34
	# Owner on the left, the gadget in their hands on the right.
	var who := r.position + Vector2(r.size.x * 0.34, floor_y - r.position.y)
	var color := Color.html(str(owner.get("color", "c9869a")))
	var seed_value := str(owner.get("name", "")).hash()
	var gadget := Rect2(who + Vector2(30, -128 + 4.0 * sin(t * 2.2)), Vector2(170, 124))
	draw_person(ci, who, 1.0, color, seed_value, t, gadget.get_center())
	Paint.glow(ci, gadget.get_center(), 110, Color(1.0, 0.88, 0.55, 0.25 + 0.1 * sin(t * 3.0)))
	DeviceArt.draw_thumb(ci, device, gadget, true, t)
	_fx(ci, r, fx, gadget.get_center(), t)
	Paint.round_outline(ci, r, 18, Color(0.24, 0.17, 0.12, 0.6), 3.0)


## A small, round, friendly person. `toward` is where their hands reach.
static func draw_person(ci: CanvasItem, feet: Vector2, s: float, color: Color, seed_value: int, t: float, toward: Vector2 = Vector2.INF) -> void:
	var skin: Color = SKIN[absi(seed_value) % SKIN.size()]
	var hair: Color = HAIR[absi(seed_value / 7) % HAIR.size()]
	var bob := sin(t * 2.2) * 2.0 * s
	var torso := Rect2(feet + Vector2(-36, -96 + bob) * s, Vector2(72, 92) * s)
	ci.draw_colored_polygon(ellipse(feet + Vector2(0, -2) * s, Vector2(44, 9) * s), Color(0, 0, 0, 0.14))
	Paint.round_rect(ci, torso, 30 * s, color.lightened(0.1), color.darkened(0.12))
	var head_c := feet + Vector2(0, -128 + bob) * s
	ci.draw_circle(head_c + Vector2(0, 3) * s, 36 * s, Color(0, 0, 0, 0.12))
	ci.draw_circle(head_c, 34 * s, skin)
	# Hair cap with a little tuft.
	ci.draw_arc(head_c + Vector2(0, 4) * s, 32 * s, PI * 1.05, PI * 1.95, 18, hair, 16 * s, true)
	ci.draw_circle(head_c + Vector2(10, -32) * s, 8 * s, hair)
	var blink := fposmod(t + float(absi(seed_value) % 100) * 0.03, 3.4) > 3.25
	for side in [-1.0, 1.0]:
		var eye := head_c + Vector2(side * 12, 2) * s
		if blink:
			ci.draw_line(eye - Vector2(4, 0) * s, eye + Vector2(4, 0) * s, Color("3a2e26"), 2.5 * s)
		else:
			ci.draw_circle(eye, 4 * s, Color("3a2e26"))
			ci.draw_circle(eye + Vector2(1.5, -1.5) * s, 1.4 * s, Color(1, 1, 1, 0.8))
		ci.draw_circle(head_c + Vector2(side * 20, 13) * s, 6 * s, Color(1.0, 0.55, 0.5, 0.35))
	ci.draw_arc(head_c + Vector2(0, 10) * s, 9 * s, 0.3, PI - 0.3, 10, Color("3a2e26"), 2.5 * s, true)
	# Arms reach toward the gadget, or wave when there is none.
	for side in [-1.0, 1.0]:
		var shoulder := torso.position + Vector2(36 + side * 30, 26) * s
		var hand: Vector2
		if toward == Vector2.INF:
			hand = shoulder + Vector2(side * 30, 10 + (-30 * sin(t * 5.0) if side > 0 else 0.0)) * s
		else:
			hand = toward + Vector2(-60 if side < 0 else -10, 30 + side * 6) * s
		ci.draw_line(shoulder, hand, color.darkened(0.2), 16 * s, true)
		ci.draw_circle(hand, 9 * s, skin)


static func _sky(time: String) -> Array:
	match time:
		"dusk":
			return [Color("f2a77a"), Color("8d6a9f")]
		"night":
			return [Color("2c3557"), Color("1d2238")]
	return [Color("a9d3e8"), Color("e8f2e4")]


static func _window(ci: CanvasItem, w: Rect2, time: String, t: float, rain: bool) -> void:
	var sky := _sky(time)
	Paint.round_rect(ci, w.grow(8), 8, Color("6b4a32"), Color("5a3d29"))
	Paint.round_rect(ci, w, 4, sky[0], sky[1])
	if time == "night":
		ci.draw_circle(w.position + Vector2(w.size.x * 0.75, w.size.y * 0.3), 14, Color("f6ebd7"))
	if rain:
		for i in 14:
			var x := w.position.x + Paint.hash01(i * 13) * w.size.x
			var y := w.position.y + fposmod(Paint.hash01(i * 7) * w.size.y + t * 160.0, w.size.y - 14)
			ci.draw_line(Vector2(x, y), Vector2(x - 3, y + 12), Color(0.85, 0.92, 1.0, 0.7), 2.0)
	ci.draw_line(Vector2(w.get_center().x, w.position.y), Vector2(w.get_center().x, w.end.y), Color("6b4a32"), 5.0)
	ci.draw_line(Vector2(w.position.x, w.get_center().y), Vector2(w.end.x, w.get_center().y), Color("6b4a32"), 5.0)


static func _floor(ci: CanvasItem, r: Rect2, top: Color, bottom: Color) -> void:
	Paint.round_rect(ci, Rect2(r.position.x, r.end.y - 50, r.size.x, 50), 0, top, bottom)


static func _room(ci: CanvasItem, r: Rect2, time: String, fx: String, t: float) -> void:
	Paint.round_rect(ci, r, 18, Color("c99d65") if time != "night" else Color("5a4a3e"), Color("a87b4c") if time != "night" else Color("3f342c"))
	_window(ci, Rect2(r.position + Vector2(r.size.x * 0.62, 26), Vector2(150, 110)), time, t, fx == "rain")
	_floor(ci, r, Color("8a5a36"), Color("6a4128"))
	Paint.round_rect(ci, Rect2(r.position + Vector2(r.size.x * 0.12, r.size.y - 44), Vector2(r.size.x * 0.6, 20)), 10, Color("e07a5f"), Color("c0563f"))
	# Lamp glow in the corner.
	Paint.glow(ci, r.position + Vector2(r.size.x * 0.08, r.size.y * 0.35), 120, Color(1, 0.85, 0.55, 0.35))
	ci.draw_line(r.position + Vector2(r.size.x * 0.08, r.size.y - 50), r.position + Vector2(r.size.x * 0.08, r.size.y * 0.35), Color("3a3128"), 5.0)
	draw_shade(ci, r.position + Vector2(r.size.x * 0.08, r.size.y * 0.35), Color("f2cc8f"))


static func draw_shade(ci: CanvasItem, c: Vector2, color: Color) -> void:
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-26, 0), c + Vector2(-14, -30), c + Vector2(14, -30), c + Vector2(26, 0)]), color)


static func _bus(ci: CanvasItem, r: Rect2, time: String, t: float) -> void:
	Paint.round_rect(ci, r, 18, Color("e8d3ad"), Color("c9b48c"))
	for i in 3:
		var w := Rect2(r.position + Vector2(30 + i * (r.size.x - 40) / 3.0, 24), Vector2((r.size.x - 40) / 3.0 - 20, 100))
		var sky := _sky(time)
		Paint.round_rect(ci, w, 12, sky[0], sky[1])
		# Trees sliding past.
		for k in 3:
			var x := w.position.x + fposmod(k * 70.0 - t * 90.0 + i * 31.0, w.size.x + 60.0) - 30.0
			if x > w.position.x + 6 and x < w.end.x - 6:
				ci.draw_circle(Vector2(x, w.end.y - 26), 18, Color("6e8b74"))
				ci.draw_line(Vector2(x, w.end.y - 10), Vector2(x, w.end.y), Color("6b4a32"), 4.0)
		Paint.round_outline(ci, w, 12, Color("8e8780"), 4.0)
	_floor(ci, r, Color("7d8a96"), Color("5d6872"))
	Paint.round_rect(ci, Rect2(r.position + Vector2(r.size.x * 0.12, r.size.y - 120), Vector2(r.size.x * 0.48, 80)), 16, Color("5b8fb0"), Color("3f6f8f"))
	ci.draw_line(r.position + Vector2(r.size.x * 0.88, 10), r.position + Vector2(r.size.x * 0.88, r.size.y - 30), Color("cfc8be"), 8.0)


static func _studio(ci: CanvasItem, r: Rect2, time: String, t: float) -> void:
	Paint.round_rect(ci, r, 18, Color("6f5f7a"), Color("4e4258"))
	var shelf_y := r.position.y + 70
	ci.draw_rect(Rect2(r.position.x + r.size.x * 0.58, shelf_y, r.size.x * 0.36, 8), Color("8a5a36"))
	var cols := [Color("e07a5f"), Color("7d9a78"), Color("f2cc8f"), Color("a9b8e0")]
	for i in 4:
		Paint.round_rect(ci, Rect2(r.position.x + r.size.x * 0.6 + i * 34, shelf_y - 40 + (i % 2) * 10, 26, 40 - (i % 2) * 10), 4, cols[i], cols[i].darkened(0.2))
	# A monitor with a little fish bobbing in it.
	var screen := Rect2(r.position + Vector2(r.size.x * 0.64, r.size.y * 0.42), Vector2(130, 80))
	Paint.round_rect(ci, screen.grow(6), 8, Color("2b211b"))
	Paint.round_rect(ci, screen, 6, Color("5b8fb0"), Color("2f5d70"))
	var fish := screen.get_center() + Vector2(sin(t * 1.5) * 34, cos(t * 2.0) * 10)
	ci.draw_circle(fish, 10, Color("f2b950"))
	ci.draw_colored_polygon(PackedVector2Array([fish + Vector2(-8, 0), fish + Vector2(-20, -8), fish + Vector2(-20, 8)]), Color("f2b950"))
	_floor(ci, r, Color("8a5a36"), Color("6a4128"))
	Paint.glow(ci, r.position + Vector2(r.size.x * 0.7, r.size.y * 0.5), 140, Color(0.6, 0.85, 1.0, 0.18))


static func _cafe(ci: CanvasItem, r: Rect2, time: String, t: float) -> void:
	Paint.round_rect(ci, r, 18, Color("7a5a44"), Color("5a3f2f"))
	_window(ci, Rect2(r.position + Vector2(r.size.x * 0.6, 26), Vector2(170, 96)), time, t, false)
	# Hanging lamp.
	var lamp := r.position + Vector2(r.size.x * 0.18, 60)
	ci.draw_line(Vector2(lamp.x, r.position.y), lamp, Color("2b211b"), 3.0)
	draw_shade(ci, lamp + Vector2(0, 26), Color("e6a23c"))
	Paint.glow(ci, lamp + Vector2(0, 40), 110, Color(1, 0.85, 0.5, 0.35))
	_floor(ci, r, Color("9a6a42"), Color("6a4128"))
	# Table with a steaming mug.
	var table := Rect2(r.position + Vector2(r.size.x * 0.58, r.size.y - 92), Vector2(r.size.x * 0.34, 14))
	Paint.round_rect(ci, table, 6, Color("c99d65"), Color("a87b4c"))
	ci.draw_line(table.get_center(), table.get_center() + Vector2(0, 52), Color("6b4a32"), 8.0)
	var mug := table.position + Vector2(table.size.x * 0.6, -30)
	Paint.round_rect(ci, Rect2(mug, Vector2(28, 30)), 6, Color("f6ebd7"), Color("ddd0bb"))
	ci.draw_arc(mug + Vector2(30, 14), 8, -PI * 0.5, PI * 0.5, 8, Color("ddd0bb"), 4.0)
	for k in 3:
		var phase := fposmod(t * 0.6 + k * 0.33, 1.0)
		ci.draw_circle(mug + Vector2(14 + sin(phase * 6.0 + k) * 5, -6 - phase * 34), 4 + phase * 5, Color(1, 1, 1, 0.35 * (1.0 - phase)))


static func _porch(ci: CanvasItem, r: Rect2, time: String, t: float) -> void:
	var sky := _sky(time)
	Paint.round_rect(ci, r, 18, sky[0], sky[1])
	if time != "day":
		ci.draw_circle(r.position + Vector2(r.size.x * 0.82, 50), 22, Color(1, 0.85, 0.6, 0.9))
	# String lights.
	var pts := PackedVector2Array()
	for i in 13:
		var x := r.position.x + i * r.size.x / 12.0
		pts.append(Vector2(x, r.position.y + 30 + sin(i / 12.0 * PI) * 30))
	ci.draw_polyline(pts, Color("3a3128"), 2.0, true)
	for i in pts.size():
		var on := 0.6 + 0.4 * sin(t * 3.0 + i)
		Paint.glow(ci, pts[i] + Vector2(0, 6), 14, Color(1, 0.85, 0.45, 0.5 * on))
		ci.draw_circle(pts[i] + Vector2(0, 6), 4, Color(1, 0.9, 0.6, on))
	_floor(ci, r, Color("b9875a"), Color("8a5a36"))
	for i in 12:
		var x := r.position.x + 14 + i * (r.size.x - 28) / 11.0
		ci.draw_line(Vector2(x, r.end.y - 110), Vector2(x, r.end.y - 50), Color("f6ebd7"), 6.0)
	ci.draw_line(Vector2(r.position.x, r.end.y - 112), Vector2(r.end.x, r.end.y - 112), Color("f6ebd7"), 8.0)


static func _garden(ci: CanvasItem, r: Rect2, time: String, t: float) -> void:
	var sky := _sky(time)
	Paint.round_rect(ci, r, 18, sky[0], sky[1])
	if time == "day":
		Paint.glow(ci, r.position + Vector2(r.size.x * 0.85, 46), 70, Color(1, 0.95, 0.6, 0.6))
		ci.draw_circle(r.position + Vector2(r.size.x * 0.85, 46), 22, Color("f8d77c"))
	for i in 10:
		var x := r.position.x + 10 + i * (r.size.x - 20) / 9.0
		Paint.round_rect(ci, Rect2(x - 10, r.end.y - 130, 20, 84), 8, Color("e8d3ad"), Color("c9b48c"))
	Paint.round_rect(ci, Rect2(r.position.x, r.end.y - 60, r.size.x, 60), 0, Color("7fae6b"), Color("5e8f56"))
	for i in 9:
		var p := Vector2(r.position.x + 20 + Paint.hash01(i * 5) * (r.size.x - 40), r.end.y - 50 + Paint.hash01(i * 9) * 20)
		var sway := sin(t * 2.0 + i) * 3.0
		ci.draw_line(p, p + Vector2(sway, -18), Color("4f7a46"), 3.0)
		var petal: Color = [Color("e07a5f"), Color("f2cc8f"), Color("c9869a")][i % 3]
		ci.draw_circle(p + Vector2(sway, -20), 6, petal)
		ci.draw_circle(p + Vector2(sway, -20), 2.5, Color("f8d77c"))


static func _fx(ci: CanvasItem, r: Rect2, fx: String, at: Vector2, t: float) -> void:
	match fx:
		"rain":
			pass  # drawn in the window
		"hearts":
			for i in 5:
				var phase := fposmod(t * 0.35 + i * 0.2, 1.0)
				var p := at + Vector2(-60 + i * 30 + sin(phase * 6.0 + i) * 10, -40 - phase * 120)
				draw_heart(ci, p, 9 + phase * 4, Color(0.88, 0.42, 0.45, 1.0 - phase))
		"notes":
			for i in 4:
				var phase := fposmod(t * 0.4 + i * 0.25, 1.0)
				var p := at + Vector2(-40 + i * 34 + sin(phase * 7.0 + i) * 12, -40 - phase * 120)
				var col := Color(0.98, 0.92, 0.8, 1.0 - phase)
				ci.draw_circle(p, 7, col)
				ci.draw_line(p + Vector2(6, 0), p + Vector2(6, -22), col, 3.0)
				ci.draw_line(p + Vector2(6, -22), p + Vector2(16, -16), col, 3.0)
		"stars":
			for i in 10:
				var p := r.position + Vector2(20 + Paint.hash01(i * 17) * (r.size.x - 40), 16 + Paint.hash01(i * 29) * r.size.y * 0.35)
				var tw := 0.5 + 0.5 * sin(t * 3.0 + i * 1.7)
				ci.draw_colored_polygon(Paint.star_points(p, 5 + 3 * tw, 2, 5, t * 0.3), Color(1, 0.95, 0.7, 0.4 + 0.6 * tw))
		"leaves":
			for i in 7:
				var phase := fposmod(t * 0.18 + i * 0.143, 1.0)
				var p := r.position + Vector2(Paint.hash01(i * 23) * r.size.x + sin(phase * 9.0 + i) * 20, phase * (r.size.y - 40))
				var leaf: Color = [Color("e6a23c"), Color("c0563f"), Color("9cc5a1")][i % 3]
				ci.draw_colored_polygon(PackedVector2Array([p + Vector2(-7, 0), p + Vector2(0, -5), p + Vector2(7, 0), p + Vector2(0, 5)]), leaf)
		_:
			for i in 6:
				var a := t * 0.8 + i * TAU / 6.0
				var p := at + Vector2(cos(a), sin(a) * 0.6) * (92 + 10 * sin(t * 2.0 + i))
				var tw := 0.5 + 0.5 * sin(t * 4.0 + i)
				ci.draw_colored_polygon(Paint.star_points(p, 4 + 5 * tw, 1.5, 4), Color(1, 0.95, 0.75, 0.5 + 0.5 * tw))


static func ellipse(c: Vector2, radii: Vector2, segments: int = 24) -> PackedVector2Array:
	var pts := PackedVector2Array()
	for i in segments:
		var a := TAU * i / segments
		pts.append(c + Vector2(cos(a) * radii.x, sin(a) * radii.y))
	return pts


static func draw_heart(ci: CanvasItem, c: Vector2, s: float, color: Color) -> void:
	ci.draw_circle(c + Vector2(-s * 0.5, -s * 0.2), s * 0.6, color)
	ci.draw_circle(c + Vector2(s * 0.5, -s * 0.2), s * 0.6, color)
	ci.draw_colored_polygon(PackedVector2Array([c + Vector2(-s * 1.05, 0), c + Vector2(s * 1.05, 0), c + Vector2(0, s * 1.2)]), color)


## A torn paper name tag, the kind that sits on a storybook dialogue card.
static func draw_name_tag(ci: CanvasItem, at: Vector2, name: String) -> void:
	var tag := Rect2(at + Vector2(-120, -30), Vector2(240, 58))
	Paint.soft_shadow(ci, tag, 4, Vector2(0, 4), 6, 0.25)
	Paint.round_rect(ci, tag, 3, Color("f7f1e4"), Color("eadcc4"))
	Paint.paper_grain(ci, tag, 6, 10)
	Paint.round_outline(ci, tag, 3, Color("3a2a22"), 2.4, 2.0)
	Paint.text_center(ci, tag, name, 28, Color("3a2a22"), true)


## Walter: an older regular with a flat cap, a white beard and a green cardigan.
## `happy` is the pickup, when the little tune is back.
static func draw_walter(ci: CanvasItem, r: Rect2, t: float, happy: bool) -> void:
	Paint.round_rect(ci, r, 16, Color("e7d3b0"), Color("cbb48e"))
	Paint.wash(ci, r, Color(0.85, 0.62, 0.32, 0.12), 4, 4)
	Paint.paper_grain(ci, r, 18, 40)
	# A cozy corner: shelf, clock, plant. Original arrangement.
	Paint.round_rect(ci, Rect2(r.position + Vector2(16, 28), Vector2(r.size.x * 0.28, 10)), 2, Color("8a5a36"), Color("6a4128"))
	Paint.round_rect(ci, Rect2(r.position + Vector2(r.size.x * 0.7, 22), Vector2(r.size.x * 0.24, 10)), 2, Color("8a5a36"), Color("6a4128"))
	ci.draw_circle(r.position + Vector2(70, 18), 16, Color("f6edd8"))
	Paint.round_outline(ci, Rect2(r.position + Vector2(54, 2), Vector2(32, 32)), 16, Color("3a2a22"), 2.0, 1.0)
	Paint.round_rect(ci, Rect2(r.end.x - 78, r.position.y + 8, 36, 28), 6, Color("c45c4a"), Color("a84838"))
	ci.draw_circle(r.position + Vector2(r.size.x - 60, 8), 14, Color("6e8b74"))
	Paint.glow(ci, r.position + Vector2(r.size.x * 0.84, 36), 70, Color(1, 0.82, 0.45, 0.4))
	var bob := sin(t * 1.6) * 1.5
	var cx := r.get_center().x
	var base_y := r.end.y - 46
	var skin := Color("e4c09a")
	var sweater := Color("5f7d55")
	# Cardigan and plaid collar.
	var torso := Rect2(cx - 92, base_y - 110 + bob, 184, 120)
	Paint.round_rect(ci, torso, 28, sweater.lightened(0.06), sweater.darkened(0.12))
	Paint.round_outline(ci, torso, 28, Color("3a2a22"), 2.2, 1.4)
	for i in 4:
		ci.draw_line(Vector2(torso.position.x + 20, torso.position.y + 24 + i * 18), Vector2(torso.end.x - 20, torso.position.y + 26 + i * 18), Color(1, 1, 1, 0.12), 1.5)
	Paint.round_rect(ci, Rect2(cx - 28, torso.position.y + 8, 56, 36), 6, Color("8d6a4a"), Color("6e5238"))
	# Head.
	var head := Vector2(cx, torso.position.y - 36 + bob)
	ci.draw_circle(head + Vector2(0, 4), 48, Color(0, 0, 0, 0.1))
	ci.draw_circle(head, 46, skin)
	# Flat cap.
	ci.draw_colored_polygon(PackedVector2Array([
		head + Vector2(-52, -6), head + Vector2(52, -4), head + Vector2(40, -28), head + Vector2(-36, -30),
	]), Color("8d6a45"))
	ci.draw_colored_polygon(PackedVector2Array([
		head + Vector2(-40, -24), head + Vector2(34, -22), head + Vector2(22, -40), head + Vector2(-26, -42),
	]), Color("6e5234"))
	Paint.round_outline(ci, Rect2(head + Vector2(-52, -32), Vector2(104, 30)), 8, Color("3a2a22"), 2.0, 1.2)
	# White beard and brows. A soft smile, wider when the console is fixed.
	ci.draw_circle(head + Vector2(0, 18), 28, Color("f4f1ea"))
	ci.draw_circle(head + Vector2(-16, 8), 10, Color("f4f1ea"))
	ci.draw_circle(head + Vector2(16, 8), 10, Color("f4f1ea"))
	for side in [-1.0, 1.0]:
		var eye := head + Vector2(side * 16, -2)
		ci.draw_line(eye + Vector2(-8, -8), eye + Vector2(6, -10), Color("c8c2b4"), 3.0)
		var blink := fposmod(t, 4.2) > 4.05
		if blink:
			ci.draw_line(eye + Vector2(-5, 0), eye + Vector2(5, 0), Color("3a2a22"), 2.0)
		else:
			ci.draw_circle(eye, 3.2, Color("3a2a22"))
			ci.draw_circle(eye + Vector2(1, -1), 1.1, Color(1, 1, 1, 0.8))
		# Crow's feet.
		ci.draw_line(eye + Vector2(side * 6, -2), eye + Vector2(side * 12, -5), Color("c49a78"), 1.2)
	var smile := 14.0 if happy else 10.0
	ci.draw_arc(head + Vector2(0, 8), smile, 0.25, PI - 0.25, 12, Color("3a2a22"), 2.2, true)
	# Hands and a tiny original console, the rounded brick he came in with.
	var held := head + Vector2(0, 78)
	ci.draw_circle(held + Vector2(-36, 8), 12, skin)
	ci.draw_circle(held + Vector2(36, 8), 12, skin)
	var brick := Rect2(held + Vector2(-30, -6), Vector2(60, 34))
	Paint.round_rect(ci, brick, 10, Color("e6dccb"), Color("cfc3ae"))
	Paint.round_outline(ci, brick, 10, Color("3a2a22"), 1.8, 1.0)
	Paint.round_rect(ci, Rect2(brick.position + Vector2(6, 6), Vector2(26, 14)), 3, Color("5c5348"), Color("3a342c"))
	Paint.round_rect(ci, Rect2(brick.position + Vector2(9, 8), Vector2(20, 10)), 2, Color("8fb56a"), Color("6e9454"))
	ci.draw_rect(Rect2(brick.position + Vector2(8, 24), Vector2(8, 3)), Color("3c3834"))
	ci.draw_rect(Rect2(brick.position + Vector2(10.5, 21.5), Vector2(3, 8)), Color("3c3834"))
	ci.draw_circle(brick.position + Vector2(46, 12), 3.5, Color("e07a5f"))
	ci.draw_circle(brick.position + Vector2(46, 22), 3.5, Color("e2b15a"))
