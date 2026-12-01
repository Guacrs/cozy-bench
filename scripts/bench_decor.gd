extends RefCounted

## Bench decorations bought in the workshop. Each is drawn from shapes, both as
## a shop icon and in the painted workshop behind the menus.

const Paint = preload("res://scripts/paint.gd")
const StoryScene = preload("res://scripts/story_scene.gd")


static func color_of(entry: Dictionary, fallback: String = "f2cc8f") -> Color:
	return Color.html(str(entry.get("color", fallback)))


## Draws one decoration filling the box `r`, sitting on its bottom edge.
static func draw_item(ci: CanvasItem, r: Rect2, entry: Dictionary, t: float) -> void:
	var col := color_of(entry)
	var base := Vector2(r.get_center().x, r.end.y)
	var s := minf(r.size.x, r.size.y) / 100.0
	match str(entry.get("spot", "")):
		"lamp":
			ci.draw_colored_polygon(StoryScene.ellipse(base + Vector2(0, -6) * s, Vector2(30, 8) * s), Color("3a3128"))
			ci.draw_line(base + Vector2(0, -8) * s, base + Vector2(-14, -52) * s, Color("3a3128"), 6 * s, true)
			ci.draw_line(base + Vector2(-14, -52) * s, base + Vector2(14, -78) * s, Color("3a3128"), 6 * s, true)
			var head := base + Vector2(14, -78) * s
			Paint.glow(ci, head + Vector2(10, 16) * s, 46 * s, Color(col.r, col.g, col.b, 0.45 + 0.1 * sin(t * 2.0)))
			ci.draw_colored_polygon(PackedVector2Array([head + Vector2(-12, -10) * s, head + Vector2(14, -16) * s, head + Vector2(30, 14) * s, head + Vector2(-2, 20) * s]), col)
		"plant":
			var pot := Rect2(base + Vector2(-22, -36) * s, Vector2(44, 36) * s)
			Paint.round_rect(ci, pot, 6 * s, Color("c0563f"), Color("9a4532"))
			if str(entry.get("id", "")).find("cactus") >= 0:
				Paint.round_rect(ci, Rect2(base + Vector2(-16, -86) * s, Vector2(32, 54) * s), 16 * s, col, col.darkened(0.2))
				Paint.round_rect(ci, Rect2(base + Vector2(10, -70) * s, Vector2(16, 26) * s), 8 * s, col.lightened(0.05), col.darkened(0.2))
				ci.draw_circle(base + Vector2(0, -88) * s, 6 * s, Color("e07a5f"))
			else:
				for i in 7:
					var a := -PI * 0.5 + (i - 3) * 0.32 + sin(t * 1.5 + i) * 0.04
					var tip := base + Vector2(0, -34) * s + Vector2(cos(a), sin(a)) * (52 + (i % 2) * 10) * s
					ci.draw_line(base + Vector2(0, -34) * s, tip, col, 9 * s, true)
					ci.draw_circle(tip, 6 * s, col.lightened(0.1))
		"mat":
			var m := Rect2(r.position + Vector2(r.size.x * 0.1, r.size.y * 0.35), Vector2(r.size.x * 0.8, r.size.y * 0.55))
			Paint.round_rect(ci, m, 8 * s, col, col.darkened(0.25))
			var gx := m.position.x + 10 * s
			while gx < m.end.x - 4:
				ci.draw_line(Vector2(gx, m.position.y + 4), Vector2(gx, m.end.y - 4), Color(1, 1, 1, 0.12), 1.0)
				gx += 12 * s
		"shelf_a":
			var mug := Rect2(base + Vector2(-20, -40) * s, Vector2(36, 40) * s)
			Paint.round_rect(ci, mug, 8 * s, col, col.darkened(0.2))
			ci.draw_arc(base + Vector2(18, -22) * s, 10 * s, -PI * 0.5, PI * 0.5, 10, col.darkened(0.2), 5 * s)
			for k in 3:
				var phase := fposmod(t * 0.5 + k * 0.33, 1.0)
				ci.draw_circle(base + Vector2(-2 + sin(phase * 6.0 + k) * 4, -46 - phase * 30) * s, (3 + phase * 4) * s, Color(1, 1, 1, 0.4 * (1.0 - phase)))
		"shelf_b":
			var radio := Rect2(base + Vector2(-34, -46) * s, Vector2(68, 46) * s)
			Paint.round_rect(ci, radio, 8 * s, col, col.darkened(0.25))
			ci.draw_circle(radio.position + Vector2(20, 24) * s, 12 * s, Color("3a2e26"))
			for k in 3:
				ci.draw_line(radio.position + Vector2(40, 14 + k * 8) * s, radio.position + Vector2(60, 14 + k * 8) * s, Color("3a2e26"), 3 * s)
			ci.draw_line(radio.position + Vector2(56, 0), radio.position + Vector2(70, -22) * s, Color("8e8780"), 2.0)
			var note_phase := fposmod(t * 0.4, 1.0)
			ci.draw_circle(radio.position + Vector2(64 + 6 * sin(t * 3.0), -10 - 30 * note_phase) * s, 4 * s, Color(1, 0.95, 0.8, 1.0 - note_phase))
		"shelf_c":
			# A sleepy round cat, breathing slowly.
			var breathe := 1.0 + 0.04 * sin(t * 1.6)
			ci.draw_colored_polygon(StoryScene.ellipse(base + Vector2(0, -18) * s, Vector2(34 * breathe, 18) * s), col)
			ci.draw_circle(base + Vector2(-26, -26) * s, 14 * s, col)
			ci.draw_colored_polygon(PackedVector2Array([base + Vector2(-36, -34) * s, base + Vector2(-34, -48) * s, base + Vector2(-26, -38) * s]), col)
			ci.draw_colored_polygon(PackedVector2Array([base + Vector2(-22, -38) * s, base + Vector2(-16, -48) * s, base + Vector2(-14, -34) * s]), col)
			ci.draw_arc(base + Vector2(-30, -26) * s, 3 * s, 0.2, PI - 0.2, 6, Color("3a2e26"), 2.0)
			ci.draw_arc(base + Vector2(-21, -26) * s, 3 * s, 0.2, PI - 0.2, 6, Color("3a2e26"), 2.0)
			ci.draw_arc(base + Vector2(30, -14) * s, 12 * s, -PI * 0.5, PI * 0.6, 10, col.darkened(0.15), 6 * s, true)
		"wall":
			var pts := PackedVector2Array()
			for i in 9:
				pts.append(r.position + Vector2(i * r.size.x / 8.0, r.size.y * 0.3 + sin(i / 8.0 * PI) * r.size.y * 0.3))
			ci.draw_polyline(pts, Color("3a3128"), 2.0, true)
			for i in pts.size():
				var on := 0.6 + 0.4 * sin(t * 3.0 + i)
				Paint.glow(ci, pts[i] + Vector2(0, 6), 12 * s + 6, Color(col.r, col.g, col.b, 0.5 * on))
				ci.draw_circle(pts[i] + Vector2(0, 6), 4, Color(col.r, col.g, col.b, on))


## Where each spot sits in the painted workshop of size `w` x `h`.
static func spot_rect(spot: String, w: float, h: float) -> Rect2:
	match spot:
		"lamp":
			return Rect2(w * 0.04, h * 0.44, 150, 150)
		"plant":
			# On the windowsill.
			return Rect2(w * 0.535, h * 0.37 - 100, 96, 108)
		"shelf_a":
			return Rect2(w * 0.75, h * 0.17 - 64, 64, 64)
		"shelf_b":
			return Rect2(w * 0.81, h * 0.17 - 70, 80, 70)
		"shelf_c":
			return Rect2(w * 0.89, h * 0.17 - 64, 90, 64)
		"wall":
			return Rect2(0, 8, w * 0.5, 70)
	return Rect2()


## Draws every decoration the player has put out, in the main-scene workshop.
static func draw_room(ci: CanvasItem, w: float, h: float, decor: Dictionary, shop: Dictionary, t: float) -> void:
	# The lamp is the big desk lamp itself, recolored by the backdrop.
	for spot in ["wall", "shelf_a", "shelf_b", "shelf_c", "plant"]:
		if not decor.has(spot):
			continue
		var entry := _entry(shop, str(decor[spot]))
		if entry.is_empty():
			continue
		draw_item(ci, spot_rect(spot, w, h), entry, t)


static func _entry(shop: Dictionary, id: String) -> Dictionary:
	for entry in shop.get("decor", []):
		if str(entry.get("id", "")) == id:
			return entry
	return {}
