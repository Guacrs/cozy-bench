extends RefCounted

## Painted art for the Barley Brick. The console and the large parts share one
## scale so the paintings keep their proportions. Buttons and the cross pad are
## drawn a little larger on the mat, inside a 72 px hit. Screws rest in the dish.
## The open shell is only the case: seats for the parts that come off it.
## Scatter seed 23023. Angles are radians, each between -15 and +15 degrees.

const DIR := "res://art/barley/"
const SCALE := 0.5
const SCREW_DRAW := 0.46
const BUTTON_PX := 58.0
const DPAD_PX := 64.0
const LAYOUT_SEED := 23023

## Centred on the painted mat, with a clear margin and room for the ring of parts.
const CONSOLE := Rect2(270, 370, 258.5, 204.5)
const SHELL_PX := Vector2(517, 409)

## Seats on the empty shell, in the painting's own pixels.
const SEATS := {
	"screen": Rect2(82, 32, 294, 198),
	"dpad": Rect2(40, 240, 116, 128),
	"button_coral": Rect2(328, 276, 74, 74),
	"button_mustard": Rect2(398, 236, 76, 76),
	"board": Rect2(168, 242, 160, 130),
}

## Where a removed piece rests. Screws cluster in the dish.
const ANGLES := {
	"cartridge": 0.1201,
	"battery_door": 0.1161,
	"batteries": -0.177,
	"back_cover": -0.1133,
	"board": -0.1274,
	"screen": -0.1288,
	"dpad": 0.1299,
	"button_coral": -0.1384,
	"button_mustard": 0.2489,
}

const FILES := {
	"cartridge": ["part_cartridge.png", "part_cartridge_grimy.png"],
	"battery_door": ["part_battery_door.png", "part_battery_door_grimy.png"],
	"batteries": ["part_cells_clean.png", "part_cells_dirty.png"],
	"back_cover": ["part_back_shell.png", "part_back_shell_grimy.png"],
	"board": ["part_pcb_fixed.png", "part_pcb_broken.png"],
	"screen": ["part_screen.png", ""],
	"dpad": ["part_dpad.png", ""],
	"button_coral": ["part_button_coral.png", ""],
	"button_mustard": ["part_button_mustard.png", ""],
	"s0": ["part_screw_a.png", ""],
	"s1": ["part_screw_b.png", ""],
	"s2": ["part_screw_c.png", ""],
	"s3": ["part_screw_a.png", ""],
}

static var _tex := {}
static var _png_cache := {}
static var _wipe: ImageTexture


static func is_barley(device: Dictionary) -> bool:
	return str(device.get("id", "")) == "barley_brick"


static func texture(file: String) -> Texture2D:
	if file.is_empty():
		return null
	if not _tex.has(file):
		var img := _load_png(file)
		_tex[file] = ImageTexture.create_from_image(img) if img != null else null
	var tex = _tex[file]
	return tex if tex is Texture2D else null


## A torn paper card. Large panels use the painted dialogue card; a missing
## texture falls back to a cream panel with an ink edge.
static func paper_style(pad: int = 24) -> StyleBox:
	var tex := texture("ui_dialogue_card.png")
	if tex == null:
		var flat := StyleBoxFlat.new()
		flat.bg_color = Color("f6ebd7")
		flat.set_corner_radius_all(18)
		flat.border_color = Color("3a2a22")
		flat.set_border_width_all(3)
		flat.set_content_margin_all(pad)
		return flat
	var style := StyleBoxTexture.new()
	style.texture = tex
	# Keep the torn edge, the leaf and the heart in the corners.
	style.set_texture_margin_all(48)
	style.set_content_margin_all(pad)
	return style


static func has_grimy(id: String) -> bool:
	return FILES.has(id) and str(FILES[id][1]) != ""


static func mat_sprite_size(id: String) -> Vector2:
	if not FILES.has(id):
		return Vector2.ZERO
	var tex := texture(str(FILES[id][0]))
	if tex == null:
		return Vector2.ZERO
	return _native(tex, id)


static func _native(tex: Texture2D, id: String) -> Vector2:
	var size := Vector2(tex.get_width(), tex.get_height())
	if id.length() == 2 and id.begins_with("s"):
		return size * SCALE * SCREW_DRAW
	if id == "button_coral" or id == "button_mustard":
		return size * (BUTTON_PX / minf(size.x, size.y))
	if id == "dpad":
		return size * (DPAD_PX / minf(size.x, size.y))
	return size * SCALE


## A part is drawn on the open shell only while it is still fitted there.
## Once it is on the mat it is not drawn on the shell, so it is never in two places.
static func shows_part_on_shell(back_off: bool, part_off: bool, part_back: bool) -> bool:
	if not back_off:
		return false
	return (not part_off) or part_back


static func shell_is_open(session) -> bool:
	return bool(session.panels_off.get("back_cover", false)) and not bool(session.panels_back.get("back_cover", false))


static func screw_rect(id: String) -> Rect2:
	var c := CONSOLE
	var at := Vector2(c.position.x + 40.0, c.position.y + 40.0)
	match id:
		"s0":
			at = Vector2(307, 400)
		"s1":
			at = Vector2(478, 397)
		"s2":
			at = Vector2(322, 563)
		"s3":
			at = Vector2(493, 535)
	return Rect2(at - Vector2(38, 38), Vector2(76, 76))


static func pry_rect() -> Rect2:
	var size := Vector2(180, 120)
	return Rect2(CONSOLE.get_center() - size * 0.5, size)


static func seat_rect(id: String) -> Rect2:
	var seat: Rect2 = SEATS[id]
	var shell := CONSOLE
	var pos := shell.position + seat.position / SHELL_PX * shell.size
	var size := seat.size / SHELL_PX * shell.size
	return Rect2(pos, size)


static func draw_bench(ci: CanvasItem) -> void:
	var bg := texture("bench_bg.png")
	if bg == null:
		return
	ci.draw_texture_rect(bg, Rect2(Vector2.ZERO, Vector2(720, 1280)), false)


static func draw_console(ci: CanvasItem, session) -> void:
	var back_off := shell_is_open(session)
	var file := "part_open_body.png" if back_off else "barley_whole.png"
	var tex := texture(file)
	if tex == null:
		return
	var rect := CONSOLE
	_shadow(ci, rect, 18)
	ci.draw_texture_rect(tex, rect, false)
	if not back_off:
		return
	var fixed := board_fixed(session)
	for id in ["board", "screen", "dpad", "button_coral", "button_mustard"]:
		var off: bool = bool(session.panels_off.get(id, false))
		var back: bool = bool(session.panels_back.get(id, false))
		if not shows_part_on_shell(true, off, back):
			continue
		_draw_fitted(ci, id, seat_rect(id), false, fixed)


static func _draw_fitted(ci: CanvasItem, id: String, box: Rect2, dirty: bool, fixed: bool) -> void:
	if not FILES.has(id):
		return
	var which := 0
	if id == "board":
		which = 0 if fixed else 1
	elif dirty and has_grimy(id):
		which = 1
	var tex := texture(str(FILES[id][which]))
	if tex == null:
		return
	var fitted := _fit(tex, box)
	_shadow(ci, fitted, 6)
	ci.draw_texture_rect(tex, fitted, false)


## Screws still in the shell, on the painted corner bosses.
static func draw_fixed_screws(ci: CanvasItem, device: Dictionary, session, _layout: Dictionary) -> void:
	for raw in device.get("screws", []):
		var id := str(raw)
		var out: bool = bool(session.screws_out.get(id, false))
		var back: bool = bool(session.screws_in.get(id, false))
		if out and not back:
			continue
		draw_id(ci, id, screw_rect(id).get_center(), 0.0)


static func draw_id(ci: CanvasItem, id: String, center: Vector2, angle: float, dirty: bool = false, board_fixed: bool = false) -> void:
	if not FILES.has(id):
		return
	var which := 0
	if id == "board":
		which = 0 if board_fixed else 1
	elif dirty and has_grimy(id):
		which = 1
	var tex := texture(str(FILES[id][which]))
	if tex == null:
		return
	var size := _native(tex, id)
	if angle != 0.0:
		ci.draw_set_transform(center, angle, Vector2.ONE)
		_shadow(ci, Rect2(-size * 0.5, size), 8)
		ci.draw_texture_rect(tex, Rect2(-size * 0.5, size), false)
		var shake := Vector2.ZERO
		if ci.has_meta("barley_shake"):
			shake = ci.get_meta("barley_shake")
		ci.draw_set_transform(shake, 0.0, Vector2.ONE)
	else:
		var rect := Rect2(center - size * 0.5, size)
		_shadow(ci, rect, 8)
		ci.draw_texture_rect(tex, rect, false)


static func board_fixed(session) -> bool:
	if session.lines_done.is_empty():
		return false
	for flag in session.lines_done.values():
		if not flag:
			return false
	return true


static func piece_dirty(session, id: String) -> bool:
	if session.clean_part(id).is_empty():
		return false
	return not bool(session.grime_done.get(id, false))


static func draw_parked(ci: CanvasItem, device: Dictionary, session, flyers: Dictionary) -> void:
	var MatParts = load("res://scripts/mat_parts.gd")
	var screws: Array = []
	var fixed := board_fixed(session)
	var dish := Rect2()
	var any_screw := false
	for part in MatParts.list(device):
		if str(part.get("role", "")) != "screw":
			continue
		screws.append(part)
		if MatParts.parked(session, part):
			any_screw = true
			var spot: Rect2 = MatParts.rect_of(part)
			dish = spot if dish.size == Vector2.ZERO else dish.merge(spot)
	if any_screw:
		dish = dish.grow(12)
		var dish_tex := texture("screw_dish.png")
		if dish_tex != null:
			_shadow(ci, dish, 12)
			ci.draw_texture_rect(dish_tex, dish, false)
		for part in screws:
			if not MatParts.parked(session, part):
				continue
			if flyers.has("screw_%s" % str(part.get("id", ""))):
				continue
			draw_id(ci, str(part.get("id", "")), MatParts.rect_of(part).get_center(), 0.2)
	for part in MatParts.list(device):
		var id := str(part.get("id", ""))
		if str(part.get("role", "")) == "screw":
			continue
		if not MatParts.parked(session, part):
			continue
		if flyers.has("piece_%s" % id):
			continue
		var angle := float(ANGLES.get(id, 0.0))
		draw_id(ci, id, MatParts.rect_of(part).get_center(), angle, piece_dirty(session, id), fixed)


static func draw_portrait(ci: CanvasItem, rect: Rect2, happy: bool) -> void:
	var tex := texture("walter_happy.png" if happy else "walter_neutral.png")
	if tex == null or rect.size.x < 4.0:
		return
	var native := Vector2(tex.get_width(), tex.get_height())
	var k := minf(rect.size.x / native.x, rect.size.y / native.y)
	var size := native * k
	var at := Rect2(rect.get_center() - size * 0.5, size)
	ci.draw_texture_rect(tex, at, false)


## Rebuild the grimy layer from the wipe mask. Called when the mask changes,
## not during drawing: a texture made inside _draw stays blank for that frame.
static func prepare_wipe(id: String, mask: Image) -> void:
	if mask == null or not has_grimy(id):
		_wipe = null
		return
	var grimy := _load_png(str(FILES[id][1]))
	if grimy == null:
		_wipe = null
		return
	var src := grimy.duplicate()
	src.convert(Image.FORMAT_RGBA8)
	var mw := float(mask.get_width())
	var mh := float(mask.get_height())
	var sw: int = src.get_width()
	var sh: int = src.get_height()
	for y in sh:
		for x in sw:
			var col: Color = src.get_pixel(x, y)
			var u := (float(x) + 0.5) / float(sw) * mw - 0.5
			var v := (float(y) + 0.5) / float(sh) * mh - 0.5
			col.a *= _mask_alpha(mask, u, v)
			src.set_pixel(x, y, col)
	if _wipe == null:
		_wipe = ImageTexture.create_from_image(src)
	else:
		_wipe.update(src)


## Clean sprite underneath, grimy sprite on top only where the wipe mask remains.
static func draw_wipe(ci: CanvasItem, id: String, rect: Rect2) -> void:
	var clean := texture(str(FILES[id][0]))
	if clean == null:
		return
	var fitted := _fit(clean, rect)
	_shadow(ci, fitted, 10)
	ci.draw_texture_rect(clean, fitted, false)
	if _wipe != null:
		ci.draw_texture_rect(_wipe, fitted, false)


static func _mask_alpha(mask: Image, u: float, v: float) -> float:
	var x0 := clampi(int(floor(u)), 0, mask.get_width() - 1)
	var y0 := clampi(int(floor(v)), 0, mask.get_height() - 1)
	var x1 := mini(x0 + 1, mask.get_width() - 1)
	var y1 := mini(y0 + 1, mask.get_height() - 1)
	var tx := clampf(u - float(x0), 0.0, 1.0)
	var ty := clampf(v - float(y0), 0.0, 1.0)
	var a: float = mask.get_pixel(x0, y0).a
	var b: float = mask.get_pixel(x1, y0).a
	var c: float = mask.get_pixel(x0, y1).a
	var d: float = mask.get_pixel(x1, y1).a
	return lerpf(lerpf(a, b, tx), lerpf(c, d, tx), ty)


## Decode the original PNG. Godot's lossless import is WebP inside a .ctex, and
## the arm64 release engine is built with the WebP module off, so load() draws
## nothing on that phone. An imported PNG's source is also left out of the APK
## even with an include filter, so each painting is packed again as a .png.bin
## sidecar, which the PNG decoder in that engine can read.
static func _load_png(file: String) -> Image:
	if file.is_empty():
		return null
	if _png_cache.has(file):
		var cached = _png_cache[file]
		return cached if cached is Image else null
	var loaded := Image.new()
	var bytes := FileAccess.get_file_as_bytes(DIR + file + ".bin")
	var err := ERR_FILE_NOT_FOUND
	if bytes.size() > 8:
		err = loaded.load_png_from_buffer(bytes)
	if err != OK:
		push_warning("Painted PNG did not decode: %s" % file)
		_png_cache[file] = null
		return null
	_png_cache[file] = loaded
	return loaded


static func _fit(tex: Texture2D, box: Rect2) -> Rect2:
	var native := Vector2(tex.get_width(), tex.get_height())
	var k := minf(box.size.x / native.x, box.size.y / native.y)
	var size := native * k
	return Rect2(box.get_center() - size * 0.5, size)


static func _shadow(ci: CanvasItem, rect: Rect2, radius: float) -> void:
	var center := rect.get_center() + Vector2(0, radius * 0.45)
	var rx := rect.size.x * 0.42
	var ry := maxf(8.0, rect.size.y * 0.12)
	var pts := PackedVector2Array()
	for i in 18:
		var a := TAU * float(i) / 18.0
		pts.append(center + Vector2(cos(a) * rx, sin(a) * ry))
	ci.draw_colored_polygon(pts, Color(0.16, 0.09, 0.04, 0.28))
