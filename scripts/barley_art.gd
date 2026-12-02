extends RefCounted

## Painted art for the Barley Brick. Every part uses the same scale as the
## whole console so the proportions in the paintings hold. The screw paintings
## are about three times life size, so they are drawn at a third of that scale.
## Small pieces keep a 72 px hit pad that is larger than the painting.

const DIR := "res://art/barley/"
const SCALE := 0.62
const SCREW_DRAW := 0.33

const CONSOLE := Rect2(202, 153, 321, 254)

## Where a removed piece rests. Screws cluster in the dish.
const ANGLES := {
	"cartridge": -0.04,
	"battery_door": 0.05,
	"batteries": -1.5708,
	"back_cover": 0.015,
	"board": -0.02,
	"screen": 0.02,
	"dpad": -0.08,
	"button_coral": 0.1,
	"button_mustard": -0.12,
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
		_tex[file] = load(DIR + file)
	return _tex[file]


static func has_grimy(id: String) -> bool:
	return FILES.has(id) and str(FILES[id][1]) != ""


static func _native(tex: Texture2D, id: String) -> Vector2:
	var size := Vector2(tex.get_width(), tex.get_height()) * SCALE
	if id.length() == 2 and id.begins_with("s"):
		size *= SCREW_DRAW
	return size


static func draw_bench(ci: CanvasItem) -> void:
	var bg := texture("bench_bg.png")
	if bg == null:
		return
	ci.draw_texture_rect(bg, Rect2(Vector2.ZERO, Vector2(720, 1280)), false)


static func draw_console(ci: CanvasItem, session) -> void:
	var back_off: bool = bool(session.panels_off.get("back_cover", false)) and not bool(session.panels_back.get("back_cover", false))
	var file := "part_open_body.png" if back_off else "barley_whole.png"
	var tex := texture(file)
	if tex == null:
		return
	var size := Vector2(tex.get_width(), tex.get_height()) * SCALE
	var rect := Rect2(CONSOLE.get_center() - size * 0.5, size)
	_shadow(ci, rect, 18)
	ci.draw_texture_rect(tex, rect, false)


## Screws still in the shell, sitting on the shared twist spots.
static func draw_fixed_screws(ci: CanvasItem, device: Dictionary, session, layout: Dictionary) -> void:
	for raw in device.get("screws", []):
		var id := str(raw)
		var out: bool = bool(session.screws_out.get(id, false))
		var back: bool = bool(session.screws_in.get(id, false))
		if out and not back:
			continue
		var spot: Rect2 = Rect2()
		if layout.has("screws") and layout["screws"].has(id):
			var raw_spot = layout["screws"][id]
			spot = Rect2(float(raw_spot["x"]), float(raw_spot["y"]), float(raw_spot["w"]), float(raw_spot["h"]))
		draw_id(ci, id, spot.get_center(), 0.0)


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
		dish = dish.grow(16)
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


static func _load_png(file: String) -> Image:
	if file.is_empty():
		return null
	if not _png_cache.has(file):
		var loaded := Image.new()
		var err := loaded.load_png_from_buffer(FileAccess.get_file_as_bytes(DIR + file))
		_png_cache[file] = loaded if err == OK else null
	var cached = _png_cache[file]
	return cached if cached is Image else null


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
