extends RefCounted

## One dirty piece at a time, big in the middle of the mat. Grime is a small
## texture over the piece's own art; a soft round brush thins it out so the
## clean color shows through. The mask stays small (80 x 80) so a phone only
## repaints a few hundred pixels per stamp.

const Paint = preload("res://scripts/paint.gd")
const BarleyArt = preload("res://scripts/barley_art.gd")
const MatParts = preload("res://scripts/mat_parts.gd")

const MASK := 80
## The brush is round on screen whatever the piece's shape: about a fingertip
## and a half, so a few passes cover a piece.
const BRUSH_PX := 104.0
## How much one pass lifts. The middle of the brush lifts fully; only the outer
## rim is softer, so the grime still thins out without hard-edged holes.
const STRENGTH := 0.8
const SOFT_RIM := 0.45
## Once this much is clean the last specks wipe away by themselves, so nobody
## hunts for a stray pixel in a corner.
const CLEAR_AT := 0.9
## The Turn button, top right of the close-up, above the piece.
const TURN_BUTTON := Rect2(578, 146, 128, 72)
const TURN_TIME := 0.22
const PART := Rect2(50, 230, 620, 520)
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
## Where the last stamp landed, so a fast swipe still wipes a continuous stripe.
var last_point := Vector2.INF
var tex_stale := false
## Mask pixels that count toward "clean": the ones mostly inside the piece.
var counted := PackedByteArray()
## Quarter turns the player has given the piece, and the angle it is drawn at
## now (it eases toward the turns).
var turns := 0
var spin := 0.0
## True while the finger that pressed Turn is still down, so it never wipes.
var on_turn := false
## True on a gadget with painted pieces (the Barley Brick): the close-up shows
## the painting, dirty on top of clean, instead of the drawn shape.
var painted := false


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
	painted = false
	turns = 0
	spin = 0.0
	counted = PackedByteArray()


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
	var aim := float(turns) * PI * 0.5
	spin = move_toward(spin, aim, delta * PI * 0.5 / TURN_TIME)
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
	on_turn = TURN_BUTTON.has_point(point)
	if on_turn:
		turns = (turns + 1) % 4
		if turns == 0:
			spin -= TAU
		last_point = Vector2.INF
		return ""
	var part: Dictionary = session.clean_part(shown_id)
	var need := str(part.get("tool", "sponge"))
	if str(session.tool) != need:
		if need == "spray":
			return "The %s wants the spray bottle." % str(part.get("name", "piece"))
		return "The %s wants the sponge." % str(part.get("name", "piece"))
	last_point = Vector2.INF
	_stroke(session, point)
	return ""


func pointer_move(session, point: Vector2) -> void:
	if phase != "closeup" or shown_id == "" or on_turn:
		return
	var part: Dictionary = session.clean_part(shown_id)
	if str(session.tool) != str(part.get("tool", "sponge")):
		return
	_stroke(session, point)


## Stamps along the path from the last point, half a brush apart.
func _stroke(session, point: Vector2) -> void:
	if last_point == Vector2.INF or phase != "closeup":
		last_point = point
		_stamp(session, point)
		_push_tex()
		return
	var step_px := BRUSH_PX * 0.5
	var steps := clampi(int(ceil(last_point.distance_to(point) / step_px)), 1, 24)
	var from := last_point
	last_point = point
	for i in range(1, steps + 1):
		if phase != "closeup":
			return
		_stamp(session, from.lerp(point, float(i) / float(steps)))
	_push_tex()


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
	var wash := Rect2(10, 130, 700, 934)
	canvas.draw_rect(wash, Color("2f6d68"))
	Paint.wash(canvas, wash, Color(1, 1, 1, 0.06), 9, 5)
	Paint.paper_grain(canvas, wash, 14, 40)
	var part: Dictionary = session.clean_part(shown_id)
	if phase == "spotless":
		var rect := fitted(session, PART)
		var mid := rect.get_center()
		var still: Vector2 = canvas.get_meta("barley_shake") if canvas.has_meta("barley_shake") else Vector2.ZERO
		canvas.draw_set_transform(still + mid, spin, Vector2.ONE)
		_draw_piece(canvas, part, Rect2(rect.position - mid, rect.size), false)
		canvas.draw_set_transform(still, 0.0, Vector2.ONE)
		_draw_sparkles(canvas, now)
		Paint.text_center(canvas, Rect2(PART.position.x, mid.y - _turned_half(rect.size).y - 84, PART.size.x, 64), "Spotless!", 48, Color("f6ebd7"), true)
	else:
		var rect := visual_rect(session)
		var c := rect.get_center()
		var shake: Vector2 = canvas.get_meta("barley_shake") if canvas.has_meta("barley_shake") else Vector2.ZERO
		canvas.draw_set_transform(shake + c, spin * slide, Vector2.ONE)
		_draw_piece(canvas, part, Rect2(rect.position - c, rect.size), true)
		canvas.draw_set_transform(shake, 0.0, Vector2.ONE)
		var reach := _turned_half(rect.size)
		Paint.text_center(canvas, Rect2(c.x - 200, c.y + reach.y + 12, 400, 32), str(part.get("name", "")), 22, Color("f6ebd7"), true)
		if phase == "closeup" and slide >= 1.0:
			_draw_turn_button(canvas)
	_draw_bar(canvas, session)


## Half the on-screen box of the piece at its current angle.
func _turned_half(size: Vector2) -> Vector2:
	var a := absf(sin(spin))
	var b := absf(cos(spin))
	return Vector2(size.x * b + size.y * a, size.x * a + size.y * b) * 0.5


func _draw_turn_button(canvas: CanvasItem) -> void:
	var r := TURN_BUTTON
	Paint.round_rect(canvas, r, 18, Color("f6edd8"), Color("e7d3b4"))
	Paint.round_outline(canvas, r, 18, Color("3a2a22"), 2.0)
	var c := r.position + Vector2(34, r.size.y * 0.5)
	var ink := Color("3a2a22")
	canvas.draw_arc(c, 15, -PI * 0.3, PI * 1.25, 20, ink, 4.0, true)
	var end := PI * 1.25
	var tip := c + Vector2(cos(end), sin(end)) * 15.0
	Paint.arrow_head(canvas, tip, Vector2(-sin(end), cos(end)) * -1.0, 10, ink)
	Paint.text_center(canvas, Rect2(r.position + Vector2(56, 0), Vector2(r.size.x - 64, r.size.y)), "Turn", 20, ink, true)


func visual_rect(session) -> Rect2:
	var home := _home(session, shown_id)
	var big := fitted(session, PART)
	if phase != "closeup":
		return home
	return Rect2(home.position.lerp(big.position, slide), home.size.lerp(big.size, slide))


## The piece at its own proportions inside a box: a back cover stays wide and
## short, a lens stays round.
func fitted(session, box: Rect2) -> Rect2:
	var natural := _natural_size(session, shown_id)
	# Fits whichever way it is turned, so turning never changes its size.
	var k := minf(minf(box.size.x / natural.x, box.size.y / natural.y), minf(box.size.x / natural.y, box.size.y / natural.x))
	var size := natural * k
	return Rect2(box.get_center() - size * 0.5, size)


func _natural_size(session, id: String) -> Vector2:
	var part: Dictionary = session.clean_part(id)
	var shape := str(part.get("shape", "panel"))
	# A painted piece is shown upright at the painting's own proportions, so the
	# wipe mask lines up with the painting edge to edge.
	if BarleyArt.is_barley(session.device) and BarleyArt.has_grimy(id):
		var tex := BarleyArt.texture(str(BarleyArt.FILES[id][0]))
		if tex != null:
			return Vector2(tex.get_width(), tex.get_height())
	if shape in ["lens", "ring", "button", "screw"]:
		return Vector2.ONE
	var spot := MatParts.rect_of(MatParts.by_id(session.device, id))
	if spot.size.x > 4.0 and spot.size.y > 4.0:
		return spot.size
	var model = session.device.get("model", null)
	if model is Dictionary:
		var size: Array = model.get("size", [3.4, 2.0, 0.6])
		return Vector2(float(size[0]), float(size[1]))
	return Vector2(1.0, 0.9)


func _home(session, id: String) -> Rect2:
	var part: Dictionary = MatParts.by_id(session.device, id)
	if not part.is_empty():
		return MatParts.fit(MatParts.rect_of(part).grow(-6), part)
	if bool(session.clean_part(id).get("on_gadget", false)):
		# Cleaned where it sits: the close-up grows out of the open gadget.
		return Rect2(240, 290, 240, 150)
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
	turns = 0
	spin = 0.0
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
	# Undo the piece's turn, so the brush lands where it looks like it does.
	var c := rect.get_center()
	var p := c + (point - c).rotated(-spin)
	var local := (p - rect.position) / rect.size
	var mx := local.x * MASK
	var my := local.y * MASK
	var rx := BRUSH_PX / rect.size.x * MASK
	var ry := BRUSH_PX / rect.size.y * MASK
	var changed := false
	for y in range(maxi(0, int(my - ry)), mini(MASK, int(my + ry) + 1)):
		for x in range(maxi(0, int(mx - rx)), mini(MASK, int(mx + rx) + 1)):
			var d := Vector2((x + 0.5 - mx) / rx, (y + 0.5 - my) / ry).length()
			if d > 1.0:
				continue
			var px := mask.get_pixel(x, y)
			if px.a <= 0.0:
				continue
			var was := px.a
			px.a = maxf(0.0, px.a - STRENGTH * clampf((1.0 - d) / SOFT_RIM, 0.0, 1.0))
			mask.set_pixel(x, y, px)
			changed = true
			if was >= 0.06 and px.a < 0.06 and counted[y * MASK + x] == 1:
				cleared += 1
	if not changed:
		return
	coverage = 0.0 if solid == 0 else float(cleared) / float(solid)
	if coverage >= CLEAR_AT and session.clean(shown_id):
		mask.fill(Color(0, 0, 0, 0))
		coverage = 1.0
		phase = "spotless"
		phase_left = 0.9
		just_cleaned = true
	tex_stale = true


func _push_tex() -> void:
	if not tex_stale or mask == null:
		return
	tex_stale = false
	if mask_tex == null:
		mask_tex = ImageTexture.create_from_image(mask)
	else:
		mask_tex.update(mask)
	if painted:
		BarleyArt.prepare_wipe(shown_id, mask)


## Grime as a layer of blotchy brown: big soft patches, smaller specks, and a
## few dark flecks, with the outline of the piece kept soft at the edge.
func _fresh_mask(session) -> void:
	var shape := str(session.clean_part(shown_id).get("shape", "panel"))
	painted = BarleyArt.is_barley(session.device) and BarleyArt.has_grimy(shown_id)
	var seed_value := shown_id.hash()
	mask = Image.create(MASK, MASK, false, Image.FORMAT_RGBA8)
	solid = 0
	cleared = 0
	counted = PackedByteArray()
	counted.resize(MASK * MASK)
	# A painted piece's grime follows the painting's own outline.
	var art: Image = null
	if painted:
		var loaded = BarleyArt._load_png(str(BarleyArt.FILES[shown_id][0]))
		if loaded is Image:
			art = loaded
	var light := Color(0.52, 0.41, 0.26)
	var dark := Color(0.29, 0.21, 0.12)
	# Old cells crust green. Other pieces stay a brown wash.
	if shape == "battery":
		light = Color(0.5, 0.62, 0.34)
		dark = Color(0.28, 0.4, 0.16)
	for y in MASK:
		for x in MASK:
			var cover := _art_cover(art, x, y) if art != null else _edge_cover(shape, x, y)
			if cover <= 0.0:
				mask.set_pixel(x, y, Color(0, 0, 0, 0))
				continue
			var n := 0.55 * _noise(seed_value, x / 14.0, y / 14.0) + 0.3 * _noise(seed_value + 7, x / 5.0, y / 5.0) + 0.15 * Paint.hash01(seed_value + x * 131 + y * 977)
			var col := light.lerp(dark, clampf(n, 0.0, 1.0))
			if Paint.hash01(seed_value + x * 37 + y * 101) > 0.965:
				col = dark.darkened(0.3)
			col.a = (0.82 + 0.16 * n) * cover
			mask.set_pixel(x, y, col)
			if cover >= 0.5:
				solid += 1
				counted[y * MASK + x] = 1
	mask_tex = ImageTexture.create_from_image(mask)
	coverage = 0.0
	if painted:
		BarleyArt.prepare_wipe(shown_id, mask)


## How much of a mask pixel lies inside the piece (2x2 samples), so the grime
## edge follows the piece's outline smoothly.
func _edge_cover(shape: String, x: int, y: int) -> float:
	var hits := 0
	for sy in 2:
		for sx in 2:
			if _inside_at(shape, Vector2(x + 0.25 + sx * 0.5, y + 0.25 + sy * 0.5)):
				hits += 1
	return hits / 4.0


## How much of a mask pixel the painting covers (its alpha, 3x3 samples).
func _art_cover(art: Image, x: int, y: int) -> float:
	var w := art.get_width()
	var h := art.get_height()
	var sum := 0.0
	for sy in 3:
		for sx in 3:
			var u := (float(x) + (0.5 + sx) / 3.0) / float(MASK)
			var v := (float(y) + (0.5 + sy) / 3.0) / float(MASK)
			sum += art.get_pixel(clampi(int(u * w), 0, w - 1), clampi(int(v * h), 0, h - 1)).a
	return sum / 9.0


## Smooth value noise in 0..1.
func _noise(seed_value: int, fx: float, fy: float) -> float:
	var ix := int(floor(fx))
	var iy := int(floor(fy))
	var tx := fx - ix
	var ty := fy - iy
	tx = tx * tx * (3.0 - 2.0 * tx)
	ty = ty * ty * (3.0 - 2.0 * ty)
	var a := Paint.hash01(seed_value + ix * 73 + iy * 919)
	var b := Paint.hash01(seed_value + (ix + 1) * 73 + iy * 919)
	var c := Paint.hash01(seed_value + ix * 73 + (iy + 1) * 919)
	var d := Paint.hash01(seed_value + (ix + 1) * 73 + (iy + 1) * 919)
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


func _inside(shape: String, x: int, y: int) -> bool:
	return _inside_at(shape, Vector2(x + 0.5, y + 0.5))


func _inside_at(shape: String, p: Vector2) -> bool:
	var mid := Vector2(MASK, MASK) * 0.5
	if shape == "lens" or shape == "button" or shape == "screw":
		return p.distance_to(mid) <= float(MASK) * 0.46
	if shape == "ring":
		var d := p.distance_to(mid)
		return d <= float(MASK) * 0.42 and d >= float(MASK) * 0.22
	var radius := 4.0
	if shape == "shell":
		radius = 10.0
	elif shape == "cover":
		radius = 12.0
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


## The piece drawn the way it looks on the mat, then its grime on top, then
## its outline again so the dirt never fuzzes past the edge.
func _draw_piece(canvas: CanvasItem, part: Dictionary, rect: Rect2, dirty: bool) -> void:
	if part.is_empty() or rect.size.x < 8.0:
		return
	var piece_id := str(part.get("id", ""))
	# Painted pieces stay painted: grimy over clean while dirty, then clean.
	if painted and piece_id == shown_id and phase in ["closeup", "spotless"]:
		BarleyArt.draw_wipe(canvas, piece_id, rect, dirty)
		return
	var art := {"id": piece_id, "shape": str(part.get("shape", "panel")), "color": str(part.get("clean", "e7d3b0"))}
	MatParts.draw_part(canvas, rect, art, 1.0)
	if dirty and mask_tex != null and phase == "closeup":
		canvas.draw_texture_rect(mask_tex, rect, false)
		_outline(canvas, art, rect)


func _outline(canvas: CanvasItem, art: Dictionary, rect: Rect2) -> void:
	var shape := str(art["shape"])
	var ink := Color.html(str(art["color"])).darkened(0.42)
	if shape in ["lens", "button", "screw"]:
		canvas.draw_arc(rect.get_center(), minf(rect.size.x, rect.size.y) * 0.46, 0, TAU, 48, ink, 3.0, true)
	elif shape == "ring":
		canvas.draw_arc(rect.get_center(), minf(rect.size.x, rect.size.y) * 0.42, 0, TAU, 48, ink, 3.0, true)
	else:
		var radius := minf(rect.size.x, rect.size.y) * 0.14 if shape == "cover" else 12.0
		Paint.round_outline(canvas, rect, radius, ink, 3.0)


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
	var text := "%d%%" % int(round(amount * 100.0))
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
