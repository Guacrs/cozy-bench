extends RefCounted

## Where every removed piece rests on the mat. Slots live on the gadget JSON.
## Screws share a round dish; everything else has its own spot.

const Paint = preload("res://scripts/paint.gd")

const ROLES := ["screw", "panel", "face", "battery", "ribbon", "shield"]
const SHAPES := ["screw", "shell", "panel", "door", "ring", "lens", "board", "button", "battery", "glass", "ribbon"]
const MAT := Rect2(16, 136, 688, 920)


static func list(device: Dictionary) -> Array:
	var raw = device.get("mat_parts", [])
	return raw if raw is Array else []


static func rect_of(part: Dictionary) -> Rect2:
	var slot = part.get("slot", {})
	if slot is Dictionary:
		return Rect2(float(slot.get("x", 0)), float(slot.get("y", 0)), float(slot.get("w", 0)), float(slot.get("h", 0)))
	return Rect2()


static func find(device: Dictionary, role: String, id: String = "") -> Dictionary:
	for part in list(device):
		if typeof(part) != TYPE_DICTIONARY:
			continue
		if str(part.get("role", "")) != role:
			continue
		if id.is_empty() or str(part.get("id", "")) == id:
			return part
	return {}


static func by_id(device: Dictionary, id: String) -> Dictionary:
	for part in list(device):
		if typeof(part) == TYPE_DICTIONARY and str(part.get("id", "")) == id:
			return part
	return {}


static func is_out(session, part: Dictionary) -> bool:
	var id := str(part.get("id", ""))
	match str(part.get("role", "")):
		"screw":
			return bool(session.screws_out.get(id, false))
		"panel":
			return bool(session.panels_off.get(id, false))
		"face":
			return bool(session.face_out)
		"battery":
			return bool(session.battery_out)
		"ribbon":
			return bool(session.ribbons_open.get(id, false))
		"shield":
			return bool(session.shield_off)
	return false


static func is_home(session, part: Dictionary) -> bool:
	var id := str(part.get("id", ""))
	match str(part.get("role", "")):
		"screw":
			return bool(session.screws_in.get(id, false))
		"panel":
			return bool(session.panels_back.get(id, false))
		"face":
			return bool(session.face_in)
		"battery":
			return bool(session.battery_in)
		"ribbon":
			return bool(session.ribbons_shut.get(id, false))
		"shield":
			return bool(session.shield_back)
	return false


## Sitting on its mat spot: off the gadget, and not yet put back.
static func parked(session, part: Dictionary) -> bool:
	return is_out(session, part) and not is_home(session, part)


static func next_panel(session) -> Dictionary:
	for part in list(session.device):
		if typeof(part) != TYPE_DICTIONARY:
			continue
		if str(part.get("role", "")) != "panel":
			continue
		var id := str(part.get("id", ""))
		if session.panels_off.has(id) and not bool(session.panels_off[id]):
			return part
	return {}


static func next_return(session) -> Dictionary:
	for part in list(session.device):
		if typeof(part) != TYPE_DICTIONARY:
			continue
		if str(part.get("role", "")) != "panel":
			continue
		var id := str(part.get("id", ""))
		if bool(session.panels_off.get(id, false)) and not bool(session.panels_back.get(id, false)):
			return part
	return {}


static func panel_ids(device: Dictionary) -> Array:
	var out: Array = []
	for part in list(device):
		if typeof(part) == TYPE_DICTIONARY and str(part.get("role", "")) == "panel":
			out.append(str(part.get("id", "")))
	return out


static func draw_part(ci: CanvasItem, rect: Rect2, part: Dictionary, alpha: float) -> void:
	if rect.size.x < 4.0 or part.is_empty():
		return
	var shape := str(part.get("shape", "panel"))
	var col := Color.html(str(part.get("color", "e7d3b0")))
	col.a = alpha
	var center := rect.get_center()
	if alpha < 0.6:
		_silhouette(ci, rect, shape)
		return
	match shape:
		"screw":
			Paint.screw(ci, center, minf(rect.size.x, rect.size.y) * 0.28, 0.4, "phillips")
		"ring":
			var outer := minf(rect.size.x, rect.size.y) * 0.42
			ci.draw_circle(center, outer, col)
			ci.draw_circle(center, outer * 0.52, Color(0.15, 0.35, 0.5, 0.55))
			ci.draw_arc(center, outer, 0, TAU, 40, col.darkened(0.35), 3.0, true)
		"lens":
			var radius := minf(rect.size.x, rect.size.y) * 0.46
			ci.draw_circle(center, radius + 4.0, Color(0, 0, 0, 0.18))
			ci.draw_circle(center, radius, col)
			ci.draw_circle(center + Vector2(-radius * 0.28, -radius * 0.28), radius * 0.22, Color(1, 1, 1, 0.55))
			ci.draw_arc(center, radius, 0, TAU, 36, col.darkened(0.3), 3.0, true)
		"button":
			_keycap(ci, rect, col)
		"battery":
			_battery(ci, rect, col)
		"board":
			_board(ci, rect, col)
		"glass":
			_glass(ci, rect, col)
		"ribbon":
			_ribbon(ci, rect, col)
		"shell":
			_housing(ci, rect, col, 28.0)
		"door":
			_housing(ci, rect, col, 16.0)
			ci.draw_rect(Rect2(rect.end.x - 18.0, center.y - 8.0, 10.0, 16.0), col.darkened(0.35))
		_:
			_housing(ci, rect, col, 16.0)


## A pale copy of the piece, so the empty spot already has its shape.
static func _silhouette(ci: CanvasItem, rect: Rect2, shape: String) -> void:
	var center := rect.get_center()
	var fill := Color(0.93, 0.96, 0.98, 0.34)
	var ink := Color(1, 1, 1, 0.8)
	if shape == "screw":
		var radius := minf(rect.size.x, rect.size.y) * 0.26
		ci.draw_circle(center, radius, fill)
		ci.draw_arc(center, radius, 0, TAU, 24, ink, 2.5, true)
		ci.draw_line(center + Vector2(-8, 0), center + Vector2(8, 0), ink, 2.0, true)
		return
	if shape == "lens" or shape == "ring":
		var outer := minf(rect.size.x, rect.size.y) * (0.46 if shape == "lens" else 0.42)
		ci.draw_circle(center, outer, fill)
		ci.draw_arc(center, outer, 0, TAU, 36, ink, 2.5, true)
		if shape == "ring":
			ci.draw_arc(center, outer * 0.5, 0, TAU, 28, ink, 2.0, true)
		return
	if shape == "button":
		_keycap(ci, rect.grow(-6), fill)
		Paint.round_outline(ci, rect.grow(-6), 18, ink, 2.5)
		return
	if shape == "ribbon":
		var band := Rect2(rect.position + Vector2(8, rect.size.y * 0.28), Vector2(rect.size.x - 16, rect.size.y * 0.44))
		Paint.round_rect(ci, band, 8, fill, Color(fill, 0.2))
		Paint.round_outline(ci, band, 8, ink, 2.5)
		return
	var radius := 22.0 if shape == "shell" else 14.0
	var box := rect.grow(-4)
	Paint.round_rect(ci, box, radius, fill, Color(fill, 0.2))
	Paint.round_outline(ci, box, radius, ink, 2.5)


static func _housing(ci: CanvasItem, rect: Rect2, col: Color, radius: float) -> void:
	Paint.soft_shadow(ci, rect, radius, Vector2(0, 6), 8, 0.28)
	Paint.round_rect(ci, rect, radius, col.lightened(0.08), col.darkened(0.12))
	Paint.round_outline(ci, rect, radius, col.darkened(0.38), 2.5)
	Paint.round_outline(ci, rect.grow(-8), maxf(8.0, radius - 6.0), Color(1, 1, 1, 0.18), 2.0)


static func _glass(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	Paint.soft_shadow(ci, rect, 16, Vector2(0, 6), 8, 0.25)
	Paint.round_rect(ci, rect, 16, Color(col.r, col.g, col.b, 0.92), col.darkened(0.18))
	Paint.round_outline(ci, rect, 16, Color(0.85, 0.94, 1.0), 3.0)
	ci.draw_line(rect.position + Vector2(rect.size.x * 0.2, 16), rect.position + Vector2(rect.size.x * 0.08, rect.size.y * 0.62), Color(1, 1, 1, 0.7), 6.0, true)


static func _keycap(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	var cap := rect.grow(-8)
	Paint.soft_shadow(ci, cap, 18, Vector2(0, 6), 8, 0.28)
	Paint.round_rect(ci, cap, 18, col.lightened(0.12), col.darkened(0.16))
	Paint.round_outline(ci, cap, 18, col.darkened(0.4), 2.5)
	Paint.dome(ci, cap.get_center(), minf(cap.size.x, cap.size.y) * 0.22, Color(1, 1, 1, 0.35))


static func _battery(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	Paint.soft_shadow(ci, rect, 12, Vector2(0, 5), 6, 0.25)
	Paint.round_rect(ci, rect, 12, col, col.darkened(0.18))
	Paint.round_outline(ci, rect, 12, col.darkened(0.4), 2.0)
	var band := Rect2(rect.position + Vector2(8, 8), Vector2(rect.size.x - 16, minf(16.0, rect.size.y * 0.22)))
	Paint.round_rect(ci, band, 6, Color("f6ebd7"), Color("e2d3b8"))
	ci.draw_rect(Rect2(rect.end.x - 2.0, rect.get_center().y - 8.0, 8.0, 16.0), Color("c9a25b"))


static func _board(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	Paint.round_rect(ci, rect, 12, col, col.darkened(0.2))
	Paint.round_outline(ci, rect, 12, col.darkened(0.45), 2.0)
	var trace := Color("c9a25b", 0.8)
	for i in 4:
		var y := rect.position.y + 18.0 + i * (rect.size.y - 28.0) / 3.0
		ci.draw_line(Vector2(rect.position.x + 14.0, y), Vector2(rect.end.x - 14.0, y), trace, 2.0, true)
	ci.draw_circle(rect.position + Vector2(rect.size.x * 0.3, rect.size.y * 0.45), 7.0, Color("d7b46a"))
	ci.draw_circle(rect.position + Vector2(rect.size.x * 0.7, rect.size.y * 0.62), 7.0, Color("d7b46a"))


static func _ribbon(ci: CanvasItem, rect: Rect2, col: Color) -> void:
	var band := Rect2(rect.position + Vector2(8, rect.size.y * 0.22), Vector2(rect.size.x - 16, rect.size.y * 0.56))
	Paint.round_rect(ci, band, 6, col, col.darkened(0.15))
	for i in 4:
		var y := band.position.y + 4.0 + i * (band.size.y - 8.0) / 3.0
		ci.draw_line(Vector2(band.position.x + 6.0, y), Vector2(band.end.x - 6.0, y), Color(0.45, 0.28, 0.1, 0.45), 1.5, true)
	Paint.round_rect(ci, Rect2(rect.position + Vector2(rect.size.x * 0.2, 8), Vector2(rect.size.x * 0.6, 16)), 4, Color("3a3a3e"), Color("26262a"))
