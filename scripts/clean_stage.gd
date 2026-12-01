extends RefCounted

## One dirty piece at a time, big in the middle of the mat. Grime is a small
## texture; scrubbing punches clear holes in it so the clean color shows through.
## The mask stays tiny on purpose, so a phone is only painting a few dozen pixels.

const Paint = preload("res://scripts/paint.gd")
const MatParts = preload("res://scripts/mat_parts.gd")

const MASK := 72
const STAMP := 18
const CLEAR_AT := 0.95
const PART := Rect2(120, 240, 480, 500)
const BAR := Rect2(36, 900, 648, 44)
const LABEL := Rect2(36, 856, 648, 36)

var phase := "idle"
var phase_left := 0.0
var shown_id := ""
var coverage := 0.0
var slide := 0.0
var sparkle := 0.0
var just_cleaned := false
var mask: Image
var mask_tex: ImageTexture
var solid := 0
var cleared := 0


func reset() -> void:
	phase = "idle"
	phase_left = 0.0
	shown_id = ""
	coverage = 0.0
	slide = 0.0
	sparkle = 0.0
	just_cleaned = false
	mask = null
	mask_tex = null
	solid = 0
	cleared = 0


func wants_draw() -> bool:
	return phase == "overview" or phase == "closeup" or phase == "spotless"


## Input stays on the close-up only while the clean step is still the job.
## Once the last piece is done, Spotless can finish drawing without eating the next tap.
func blocking(session) -> bool:
	if str(session.current_step()) != "clean":
		return false
	if wants_draw():
		return true
	return not session.clean_parts().is_empty()


func prepare(session) -> void:
	if phase == "idle" and str(session.current_step()) == "clean" and not session.clean_parts().is_empty():
		_enter_overview(session)


func tick(delta: float, session) -> void:
	prepare(session)
	sparkle += delta
	if phase == "overview":
		phase_left -= delta
		if phase_left <= 0.0:
			_enter_closeup(session)
			slide = 0.0
	elif phase == "closeup":
		slide = minf(1.0, slide + delta * 3.4)
	elif phase == "spotless":
		phase_left -= delta
		if phase_left <= 0.0:
			if str(session.next_clean_id()) == "":
				phase = "idle"
			else:
				_enter_overview(session)


## Starts a stroke. Returns a gentle note when the tool is wrong, or "".
func pointer_down(session, point: Vector2) -> String:
	prepare(session)
	if phase == "spotless" and str(session.next_clean_id()) == "":
		phase = "idle"
		return ""
	if phase != "closeup":
		_enter_closeup(session)
		slide = 1.0
	if shown_id == "":
		return ""
	var part: Dictionary = session.clean_part(shown_id)
	var need := str(part.get("tool", "sponge"))
	if str(session.tool) != need:
		if need == "spray":
			return "The %s wants the spray bottle." % str(part.get("name", "piece"))
		return "The %s wants the sponge." % str(part.get("name", "piece"))
	_stamp(session, point)
	return ""


func pointer_move(session, point: Vector2) -> void:
	if phase != "closeup" or shown_id == "":
		return
	var part: Dictionary = session.clean_part(shown_id)
	if str(session.tool) != str(part.get("tool", "sponge")):
		return
	_stamp(session, point)


func take_cleaned() -> bool:
	var done := just_cleaned
	just_cleaned = false
	return done


func draw(canvas: CanvasItem, session, now: float) -> void:
	prepare(session)
	if phase == "idle":
		return
	if phase == "overview":
		_draw_overview(canvas, session)
		_draw_bar(canvas, session)
		return
	# The close-up covers the mat. The piece slides in from its own spot.
	canvas.draw_rect(Rect2(10, 130, 700, 934), Color("1d4e73"))
	if phase == "spotless":
		_draw_piece(canvas, session, _part_by_id(session, shown_id), PART, false)
		_draw_sparkles(canvas, now)
		Paint.text_center(canvas, Rect2(PART.position.x, PART.position.y + 24, PART.size.x, 64), "Spotless!", 48, Color("f6ebd7"), true)
	else:
		var rect := visual_rect(session)
		_draw_piece(canvas, session, _part_by_id(session, shown_id), rect, true)
		var part: Dictionary = session.clean_part(shown_id)
		Paint.text_center(canvas, Rect2(rect.position.x, rect.end.y + 8, rect.size.x, 32), str(part.get("name", "")), 22, Color("f6ebd7"), true)
	_draw_bar(canvas, session)


func visual_rect(session) -> Rect2:
	var home := _home(session, shown_id)
	if phase != "closeup":
		return home
	return Rect2(home.position.lerp(PART.position, slide), home.size.lerp(PART.size, slide))


func _home(session, id: String) -> Rect2:
	var part: Dictionary = MatParts.by_id(session.device, id)
	if not part.is_empty():
		return MatParts.rect_of(part)
	return slot_rect(_index_of(session, id))


static func slot_rect(index: int) -> Rect2:
	var col := index % 3
	var row := int(index / 3.0)
	return Rect2(40 + col * 224, 300 + row * 250, 200, 210)


func _enter_overview(session) -> void:
	var id := str(session.next_clean_id())
	if id == "":
		phase = "idle"
		return
	shown_id = id
	_fresh_mask(session)
	phase = "overview"
	phase_left = 0.85
	slide = 0.0
	coverage = 0.0


func _enter_closeup(session) -> void:
	var id := str(session.next_clean_id())
	if id == "":
		phase = "idle"
		return
	if id != shown_id or mask == null:
		shown_id = id
		_fresh_mask(session)
		coverage = 0.0
	phase = "closeup"


func _stamp(session, point: Vector2) -> void:
	if mask == null:
		_fresh_mask(session)
	var rect := visual_rect(session)
	if rect.size.x < 1.0 or rect.size.y < 1.0:
		return
	var local := (point - rect.position) / rect.size
	var mx := int(local.x * MASK)
	var my := int(local.y * MASK)
	var shape := str(session.clean_part(shown_id).get("shape", "panel"))
	var changed := false
	for y in range(maxi(0, my - STAMP), mini(MASK, my + STAMP + 1)):
		for x in range(maxi(0, mx - STAMP), mini(MASK, mx + STAMP + 1)):
			if Vector2(x - mx, y - my).length() > float(STAMP):
				continue
			if not _inside(shape, x, y):
				continue
			if mask.get_pixel(x, y).a < 0.2:
				continue
			mask.set_pixel(x, y, Color(0, 0, 0, 0))
			cleared += 1
			changed = true
	if not changed:
		return
	if mask_tex == null:
		mask_tex = ImageTexture.create_from_image(mask)
	else:
		mask_tex.update(mask)
	coverage = 0.0 if solid == 0 else float(cleared) / float(solid)
	if coverage >= CLEAR_AT and session.clean(shown_id):
		coverage = 1.0
		phase = "spotless"
		phase_left = 0.9
		just_cleaned = true


func _fresh_mask(session) -> void:
	var shape := str(session.clean_part(shown_id).get("shape", "panel"))
	mask = Image.create(MASK, MASK, false, Image.FORMAT_RGBA8)
	solid = 0
	cleared = 0
	for y in MASK:
		for x in MASK:
			if _inside(shape, x, y):
				var n := (x * 3 + y * 5) % 7
				mask.set_pixel(x, y, Color(0.40 + n * 0.018, 0.30, 0.18, 0.95))
				solid += 1
			else:
				mask.set_pixel(x, y, Color(0, 0, 0, 0))
	mask_tex = ImageTexture.create_from_image(mask)
	coverage = 0.0


func _inside(shape: String, x: int, y: int) -> bool:
	var p := Vector2(x + 0.5, y + 0.5)
	var mid := Vector2(MASK, MASK) * 0.5
	if shape == "lens" or shape == "button":
		return p.distance_to(mid) <= float(MASK) * 0.46
	if shape == "ring":
		var d := p.distance_to(mid)
		return d <= float(MASK) * 0.46 and d >= float(MASK) * 0.22
	var radius := 8.0 if shape == "shell" else 4.0
	var box := Rect2(1, 1, MASK - 2, MASK - 2).grow(-radius)
	var nearest := Vector2(clampf(p.x, box.position.x, box.end.x), clampf(p.y, box.position.y, box.end.y))
	return p.distance_to(nearest) <= radius


func _draw_overview(canvas: CanvasItem, session) -> void:
	for part in session.clean_parts():
		var id := str(part.get("id", ""))
		if bool(session.grime_done.get(id, false)):
			continue
		var rect := _home(session, id)
		var icon := Rect2(rect.end.x - 58, rect.position.y + 6, 48, 48)
		if icon.end.x > rect.end.x:
			icon.position.x = rect.position.x + 4
		_draw_tool_icon(canvas, icon, str(part.get("tool", "sponge")))


func _draw_piece(canvas: CanvasItem, _session, part: Dictionary, rect: Rect2, dirty: bool) -> void:
	if part.is_empty() or rect.size.x < 8.0:
		return
	var shape := str(part.get("shape", "panel"))
	var color := Color.html(str(part.get("clean", "e7d3b0")))
	if shape == "lens" or shape == "button":
		var radius := minf(rect.size.x, rect.size.y) * 0.46
		canvas.draw_circle(rect.get_center(), radius, color)
		canvas.draw_arc(rect.get_center(), radius, 0, TAU, 40, color.darkened(0.28), 4.0, true)
	elif shape == "ring":
		var outer := minf(rect.size.x, rect.size.y) * 0.46
		canvas.draw_circle(rect.get_center(), outer, color)
		canvas.draw_circle(rect.get_center(), outer * 0.48, Color(0.12, 0.28, 0.4, 0.55))
	else:
		var radius := 42.0 if shape == "shell" else 22.0
		Paint.round_rect(canvas, rect, radius, color, color.darkened(0.14))
		if shape == "shell":
			Paint.round_outline(canvas, rect.grow(-10), radius - 6, color.darkened(0.22), 4.0)
		if shape == "glass":
			Paint.round_rect(canvas, Rect2(rect.position + Vector2(rect.size.x * 0.12, rect.size.y * 0.1), Vector2(rect.size.x * 0.34, maxf(10.0, rect.size.y * 0.08))), 8, Color(1, 1, 1, 0.4), Color(1, 1, 1, 0.05))
	if dirty and mask_tex != null and (str(part.get("id", "")) == shown_id or phase == "overview"):
		if phase == "overview":
			var wash := Color(0.42, 0.32, 0.2, 0.88)
			if shape == "lens":
				canvas.draw_circle(rect.get_center(), minf(rect.size.x, rect.size.y) * 0.46, wash)
			else:
				Paint.round_rect(canvas, rect, 22, wash, wash)
		else:
			canvas.draw_texture_rect(mask_tex, rect, false)


func _draw_sparkles(canvas: CanvasItem, now: float) -> void:
	var center := PART.get_center()
	for i in 10:
		var angle := now * 2.4 + float(i) * TAU / 10.0
		var radius := 150.0 + 28.0 * sin(now * 3.0 + float(i))
		var at := center + Vector2(cos(angle), sin(angle)) * radius
		var col := Color("f2b950") if i % 2 == 0 else Color("f6ebd7")
		canvas.draw_circle(at, 7.0, col)


func _draw_bar(canvas: CanvasItem, session) -> void:
	var amount := coverage
	if phase == "overview":
		var done := 0
		var total := 0
		for flag in session.grime_done.values():
			total += 1
			if flag:
				done += 1
		amount = 0.0 if total == 0 else float(done) / float(total)
	if phase == "spotless":
		amount = 1.0
	Paint.round_rect(canvas, BAR, 16, Color(1, 1, 1, 0.16), Color(0, 0, 0, 0.18))
	if amount > 0.01:
		var fill := BAR
		fill.size.x = maxf(18.0, BAR.size.x * clampf(amount, 0.0, 1.0))
		Paint.round_rect(canvas, fill, 16, Color("b7d7a8"), Color("6e8b74"))
	var text := "Spotless!" if phase == "spotless" else "%d%%" % int(round(amount * 100.0))
	Paint.text_center(canvas, LABEL, text, 26, Color("f6ebd7"), true)


func _draw_tool_icon(canvas: CanvasItem, rect: Rect2, tool: String) -> void:
	Paint.round_rect(canvas, rect, 12, Color("f6ebd7"), Color("e7d3b0"))
	var c := rect.get_center()
	if tool == "spray":
		Paint.round_rect(canvas, Rect2(c + Vector2(-8, -6), Vector2(16, 22)), 4, Color("6f8f9a"), Color("4e6a74"))
		canvas.draw_line(c + Vector2(0, -6), c + Vector2(0, -16), Color("3a2e26"), 3.0, true)
		canvas.draw_circle(c + Vector2(8, -14), 4, Color("d7e8f5"))
	else:
		Paint.round_rect(canvas, Rect2(c + Vector2(-14, -8), Vector2(28, 18)), 6, Color("e7c56b"), Color("c9a24e"))
	var caption := "Spray" if tool == "spray" else "Sponge"
	Paint.text_center(canvas, Rect2(rect.position.x - 20, rect.end.y - 2, rect.size.x + 40, 22), caption, 14, Color("3a2e26"), true)


func _index_of(session, id: String) -> int:
	var index := 0
	for part in session.clean_parts():
		if str(part.get("id", "")) == id:
			return index
		index += 1
	return 0


func _part_by_id(session, id: String) -> Dictionary:
	return session.clean_part(id)
