extends RefCounted

## Painted art for the Barley Brick.
##
## The console is seen three ways. Face up when Walter hands it over and when it
## powers on. Face down for the take-apart: the story card sits in its bay at the
## top, the battery door covers the cells, and four screws hold the back shell.
## With the back shell off, the inside of the front half shows: plain plastic
## walls and posts, the board on top, and under it the screen, cross pad and
## buttons sitting in their windows (mirrored, because it is face down).
##
## Every piece is drawn at one size wherever it is: in the gadget, in flight and
## on the mat. HOME says where it sits in the gadget (in the painting's pixels);
## the mat spots live in the device JSON.

const DIR := "res://art/barley/"
const SCREW_DRAW := 0.23

## Centred on the painted mat, with a clear margin and room for the ring of parts.
const CONSOLE := Rect2(270, 370, 258.5, 204.5)
const SHELL_PX := Vector2(517, 409)

## On-screen size of each piece, upright as painted.
const SIZE := {
	"cartridge": Vector2(86, 92),
	"battery_door": Vector2(78, 134),
	"batteries": Vector2(73, 103),
	"back_cover": Vector2(256, 200),
	"board": Vector2(200, 158),
	"screen": Vector2(140, 101),
	"dpad": Vector2(60, 60),
	"button_coral": Vector2(44, 44),
	"button_mustard": Vector2(44, 44),
}

## The door and the cells lie on their side in the console, and stay that way on the mat.
const TURN := {
	"battery_door": PI * 0.5,
	"batteries": PI * 0.5,
}

## Where each piece sits in the gadget, in the painting's pixels. The first three
## are on the back; the board and the face parts are in the opened front half.
const HOME := {
	"cartridge": Vector2(258, 46),
	"battery_door": Vector2(258, 262),
	"batteries": Vector2(258, 262),
	"back_cover": Vector2(258.5, 204.5),
	"board": Vector2(258, 226),
	"screen": Vector2(288, 131),
	"dpad": Vector2(419, 304),
	"button_coral": Vector2(152, 313),
	"button_mustard": Vector2(81, 274),
}

## The four screw bosses on the back, in the painting's pixels.
const SCREWS := {
	"s0": Vector2(65, 62),
	"s1": Vector2(452, 62),
	"s2": Vector2(65, 332),
	"s3": Vector2(452, 332),
}

## Pieces on the back, top of the stack first; and pieces in the open front half.
const BACK_PARTS := ["batteries", "battery_door", "cartridge"]
const INSIDE_PARTS := ["screen", "dpad", "button_coral", "button_mustard", "board"]

## The battery contact is the H-shaped strip in the back shell's cell bay. Offset
## from the shell's centre, in screen pixels at the shell's drawn size.
const CONTACT_OFFSET := Vector2(-4.0, 23.6)

## How each piece lies on the mat, on top of TURN. Radians, within 15 degrees.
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

## How long the console takes to turn over.
const FLIP_TIME := 0.45

static var _tex := {}
static var _png_cache := {}
static var _wipe: ImageTexture
static var _layout_src = null
static var _layout_out: Dictionary = {}
static var _layout_device := ""


## The painted Barley Brick. A 3D test fixture that borrows its id is not painted.
static func is_barley(device: Dictionary) -> bool:
	return str(device.get("id", "")) == "barley_brick" and not (device.get("model", null) is Dictionary)


static func texture(file: String) -> Texture2D:
	if file.is_empty():
		return null
	if not _tex.has(file):
		var img := _load_png(file)
		_tex[file] = ImageTexture.create_from_image(img) if img != null else null
	var tex = _tex[file]
	return tex if tex is Texture2D else null


## A torn paper card for menus and buttons. The plain card has no leaf or heart,
## so text laid over it never sits on a drawing. A missing texture falls back to
## a cream panel with an ink edge.
static func paper_style(pad: int = 24) -> StyleBox:
	var tex := texture("ui_paper_plain.png")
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
	# Keep the torn edge in the corners.
	style.set_texture_margin_all(48)
	style.set_content_margin_all(pad)
	return style


static func has_grimy(id: String) -> bool:
	return FILES.has(id) and str(FILES[id][1]) != ""


## A painting pixel on the console, as a point on screen.
static func on_console(p: Vector2) -> Vector2:
	return CONSOLE.position + p / SHELL_PX * CONSOLE.size


## The size a piece is drawn at, upright. The same on the gadget and on the mat.
static func mat_sprite_size(id: String) -> Vector2:
	if SIZE.has(id):
		return SIZE[id]
	if not FILES.has(id):
		return Vector2.ZERO
	var tex := texture(str(FILES[id][0]))
	if tex == null:
		return Vector2.ZERO
	return Vector2(tex.get_width(), tex.get_height()) * SCREW_DRAW


static func turn_of(id: String) -> float:
	return float(TURN.get(id, 0.0))


## How a piece lies on the mat: its turn plus its scatter tilt.
static func mat_angle(id: String) -> float:
	return turn_of(id) + float(ANGLES.get(id, 0.0))


## Where a piece sits in the gadget, on screen.
static func piece_home(id: String) -> Vector2:
	if HOME.has(id):
		return on_console(HOME[id])
	if SCREWS.has(id):
		return on_console(SCREWS[id])
	return CONSOLE.get_center()


## The two buttons sit closer together than two 72 px touch areas, so their
## areas lean apart (each still covers its own button).
const TOUCH_SHIFT := {
	"button_mustard": Vector2(-12, -12),
	"button_coral": Vector2(26, 11),
}


## The touch area of a piece still in the gadget: its drawn box, at least 72 px.
static func piece_rect(id: String) -> Rect2:
	var size: Vector2 = SIZE.get(id, Vector2(72, 72))
	if absf(sin(turn_of(id))) > 0.5:
		size = Vector2(size.y, size.x)
	if id == "back_cover":
		size = Vector2(180, 120)
	size = Vector2(maxf(size.x, 72.0), maxf(size.y, 72.0))
	return Rect2(piece_home(id) + Vector2(TOUCH_SHIFT.get(id, Vector2.ZERO)) - size * 0.5, size)


## A part is drawn in the open front half only while it is still fitted there.
## Once it is on the mat it is not drawn in the gadget, so it is never in two places.
static func shows_part_on_shell(back_off: bool, part_off: bool, part_back: bool) -> bool:
	if not back_off:
		return false
	return (not part_off) or part_back


static func shell_is_open(session) -> bool:
	return bool(session.panels_off.get("back_cover", false)) and not bool(session.panels_back.get("back_cover", false))


static func fitted(session, id: String) -> bool:
	return not bool(session.panels_off.get(id, false)) or bool(session.panels_back.get(id, false))


## Which way up the console should lie for this moment of the repair.
## "face" before it is turned over and once it is ready to power on,
## "inside" while the back shell is off, otherwise "back".
static func side_for(session, turned: bool) -> String:
	var step := str(session.current_step())
	if not turned or step == "power_on" or step == "done":
		return "face"
	if shell_is_open(session):
		return "inside"
	return "back"


static func screw_rect(id: String) -> Rect2:
	var at := on_console(SCREWS.get(id, Vector2(258, 204)))
	return Rect2(at - Vector2(38, 38), Vector2(76, 76))


static func pry_rect() -> Rect2:
	var size := Vector2(180, 120)
	return Rect2(CONSOLE.get_center() - size * 0.5, size)


## The shared layout with the Barley Brick's own spots swapped in: screws on the
## back, the battery contact in the back shell's cell bay on the mat, the spare
## contact and the old one on the mat beside it.
static func adjust_layout(layout: Dictionary, device: Dictionary) -> Dictionary:
	if is_same(layout, _layout_src) and _layout_device == str(device.get("id", "")):
		return _layout_out
	var out: Dictionary = layout.duplicate(true)
	var screws: Dictionary = out.get("screws", {})
	for id in SCREWS.keys():
		screws[id] = _rect_dict(screw_rect(id))
	out["screws"] = screws
	out["device_body"] = _rect_dict(CONSOLE)
	out["shell"] = _rect_dict(pry_rect())
	var slots: Dictionary = out.get("slots", {})
	slots["slot_a"] = _rect_dict(contact_rect(device))
	out["slots"] = slots
	var tray: Dictionary = out.get("tray", {})
	tray["part0"] = _rect_dict(Rect2(356, 826, 112, 76))
	tray["discard"] = _rect_dict(Rect2(220, 880, 112, 76))
	out["tray"] = tray
	_layout_src = layout
	_layout_device = str(device.get("id", ""))
	_layout_out = out
	return out


static func _rect_dict(r: Rect2) -> Dictionary:
	return {"x": r.position.x, "y": r.position.y, "w": r.size.x, "h": r.size.y}


## The battery contact's spot: the cell bay of the back shell where it rests on the mat.
static func contact_center(device: Dictionary) -> Vector2:
	var MatParts = load("res://scripts/mat_parts.gd")
	var shell: Dictionary = MatParts.by_id(device, "back_cover")
	var center: Vector2 = MatParts.rect_of(shell).get_center() if not shell.is_empty() else CONSOLE.get_center()
	return center + CONTACT_OFFSET.rotated(mat_angle("back_cover"))


static func contact_rect(device: Dictionary) -> Rect2:
	return Rect2(contact_center(device) - Vector2(56, 38), Vector2(112, 76))


## Builds the pictures made in code ahead of time, so turning the console
## over never waits on them.
static func warm_up() -> void:
	for file in ["barley_back.png", "barley_inside.png", "part_cells_clean.png", "part_cells_dirty.png", "ui_paper_plain.png"]:
		texture(file)


static func draw_bench(ci: CanvasItem) -> void:
	var bg := texture("bench_bg.png")
	if bg == null:
		return
	ci.draw_texture_rect(bg, Rect2(Vector2.ZERO, Vector2(720, 1280)), false)


## The console the way it lies now. squash runs 1 to 0 to 1 as it turns over,
## so the painting narrows to its edge and opens again on the other side.
## Pieces in `skip` are in flight and drawn by the caller.
static func draw_console(ci: CanvasItem, session, side: String, squash: float = 1.0, skip: Dictionary = {}) -> void:
	var file := "barley_whole.png"
	if side == "back":
		file = "barley_back.png"
	elif side == "inside":
		file = "barley_inside.png"
	var tex := texture(file)
	if tex == null:
		return
	var c := CONSOLE.get_center()
	var sx := maxf(0.04, squash)
	_shadow(ci, Rect2(c - CONSOLE.size * Vector2(sx, 1.0) * 0.5, CONSOLE.size * Vector2(sx, 1.0)), 18)
	ci.draw_set_transform(c + _shake(ci), 0.0, Vector2(sx, 1.0))
	ci.draw_texture_rect(tex, Rect2(-CONSOLE.size * 0.5, CONSOLE.size), false)
	_reset(ci)
	if squash < 0.999:
		return
	if side == "back":
		for id in BACK_PARTS:
			if fitted(session, id) and not skip.has("piece_%s" % id):
				draw_id(ci, id, piece_home(id), turn_of(id), piece_dirty(session, id))
	elif side == "inside":
		var fixed := board_fixed(session)
		for id in INSIDE_PARTS:
			if fitted(session, id) and not skip.has("piece_%s" % id):
				if id == "board":
					draw_id(ci, id, piece_home(id), turn_of(id), false, fixed)
				else:
					draw_back_of(ci, id, piece_home(id))


static func _shake(ci: CanvasItem) -> Vector2:
	return ci.get_meta("barley_shake") if ci.has_meta("barley_shake") else Vector2.ZERO


static func _reset(ci: CanvasItem) -> void:
	ci.draw_set_transform(_shake(ci), 0.0, Vector2.ONE)


## A piece drawn centred on a point, turned by angle, at its one size.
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
	var size := mat_sprite_size(id)
	ci.draw_set_transform(center + _shake(ci), angle, Vector2.ONE)
	_shadow(ci, Rect2(-size * 0.5, size), 8)
	ci.draw_texture_rect(tex, Rect2(-size * 0.5, size), false)
	_reset(ci)


## A face part seen from inside the console: its back, not its painted front.
## The screen is a grey module with its ribbon; the cross pad and buttons are
## dark rubber, mirrored, with the pale stem each one presses.
static func draw_back_of(ci: CanvasItem, id: String, center: Vector2) -> void:
	var size := mat_sprite_size(id)
	var shake := _shake(ci)
	if id == "screen":
		var plate := Rect2(center - size * 0.5, size).grow(-4)
		ci.draw_rect(Rect2(plate.position + Vector2(2, 3), plate.size), Color(0.1, 0.06, 0.03, 0.35))
		ci.draw_rect(plate, Color("767b7f"))
		ci.draw_rect(plate.grow(-8), Color("868c90"))
		ci.draw_rect(plate, Color("3f4346"), false, 2.0)
		for corner in [plate.position, Vector2(plate.end.x, plate.position.y), Vector2(plate.position.x, plate.end.y), plate.end]:
			var c: Vector2 = corner + (plate.get_center() - corner).normalized() * 10.0
			ci.draw_circle(c, 4.0, Color("4a4f52"))
		var ribbon := Rect2(Vector2(plate.get_center().x - 22, plate.end.y - 18), Vector2(44, 22))
		ci.draw_rect(ribbon, Color("d79a3c"))
		for i in 5:
			ci.draw_line(ribbon.position + Vector2(5 + i * 8, 3), ribbon.position + Vector2(5 + i * 8, ribbon.size.y - 2), Color("a8701f"), 1.0)
		return
	var tex := texture(str(FILES[id][0]))
	if tex == null:
		return
	ci.draw_set_transform(center + shake, 0.0, Vector2(-1, 1))
	ci.draw_texture_rect(tex, Rect2(-size * 0.5, size), false, Color(0.34, 0.31, 0.3))
	_reset(ci)
	ci.draw_circle(center, 7.0, Color("bdb3a3"))
	ci.draw_circle(center, 7.0, Color("5a5048"), false, 1.5)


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


## The pieces resting on the mat. Screws share one dish that keeps its size
## while any screw is in it.
static func draw_parked(ci: CanvasItem, device: Dictionary, session, flyers: Dictionary) -> void:
	var MatParts = load("res://scripts/mat_parts.gd")
	var fixed := board_fixed(session)
	var dish := Rect2()
	var any_screw := false
	var screws: Array = []
	for part in MatParts.list(device):
		if str(part.get("role", "")) != "screw":
			continue
		screws.append(part)
		var spot: Rect2 = MatParts.rect_of(part)
		dish = spot if dish.size == Vector2.ZERO else dish.merge(spot)
		if MatParts.parked(session, part) or flyers.has("screw_%s" % str(part.get("id", ""))):
			any_screw = true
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
		draw_id(ci, id, MatParts.rect_of(part).get_center(), mat_angle(id), piece_dirty(session, id), fixed)


## The battery contact strip, sitting in the back shell's bay or on the mat.
## "dead" is crusted green, "new" is bright brass.
static func draw_contact(ci: CanvasItem, center: Vector2, angle: float, state: String) -> void:
	var brass := Color("d9b45a") if state == "new" else Color("9c8a55")
	ci.draw_set_transform(center + _shake(ci), angle, Vector2.ONE)
	var plate := Rect2(Vector2(-44, -9), Vector2(88, 18))
	ci.draw_rect(Rect2(plate.position + Vector2(2, 3), plate.size), Color(0.1, 0.06, 0.03, 0.35))
	ci.draw_rect(plate, brass)
	ci.draw_rect(Rect2(plate.position, Vector2(plate.size.x, 4)), brass.lightened(0.35))
	ci.draw_rect(plate, brass.darkened(0.45), false, 2.0)
	# A little coil spring at each end.
	for side in [-1.0, 1.0]:
		var x: float = side * 36.0
		for k in 3:
			ci.draw_arc(Vector2(x, -2.0 + k * 4.0), 6.0, PI, TAU, 8, brass.darkened(0.3), 2.0, true)
	if state == "dead":
		var crust := Color("6f9b5a")
		for i in 7:
			var p := Vector2(-34.0 + i * 11.0, -3.0 + 6.0 * sin(i * 2.3))
			ci.draw_circle(p, 3.5 + 2.0 * absf(sin(i * 1.7)), Color(crust, 0.85))
		ci.draw_circle(Vector2(18, 4), 5.0, Color("4f7a44"))
	_reset(ci)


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
## Each piece's painting is a different size, so the texture is made again
## whenever the size changes.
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
	if _wipe == null or _wipe.get_width() != sw or _wipe.get_height() != sh:
		_wipe = ImageTexture.create_from_image(src)
	else:
		_wipe.update(src)


## Clean sprite underneath, grimy sprite on top only where the wipe mask remains.
## Once a piece is spotless, pass dirty = false and only the clean painting shows.
static func draw_wipe(ci: CanvasItem, id: String, rect: Rect2, dirty: bool = true) -> void:
	var clean := texture(str(FILES[id][0]))
	if clean == null:
		return
	var fitted_rect := _fit(clean, rect)
	_shadow(ci, fitted_rect, 10)
	ci.draw_texture_rect(clean, fitted_rect, false)
	if dirty and _wipe != null:
		ci.draw_texture_rect(_wipe, fitted_rect, false)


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
## sidecar, which the PNG decoder in that engine can read. The console's back,
## the plain card and the recoloured cells are made here from those paintings.
static func _load_png(file: String) -> Image:
	if file.is_empty():
		return null
	if _png_cache.has(file):
		var cached = _png_cache[file]
		return cached if cached is Image else null
	if file == "ui_paper_plain.png":
		_png_cache[file] = _plain_paper()
		return _png_cache[file]
	if file == "barley_back.png":
		_png_cache[file] = _console_back()
		return _png_cache[file]
	if file == "barley_inside.png":
		_png_cache[file] = _shell_inside()
		return _png_cache[file]
	var loaded := Image.new()
	var bytes := FileAccess.get_file_as_bytes(DIR + file + ".bin")
	var err := ERR_FILE_NOT_FOUND
	if bytes.size() > 8:
		err = loaded.load_png_from_buffer(bytes)
	if err != OK:
		push_warning("Painted PNG did not decode: %s" % file)
		_png_cache[file] = null
		return null
	if file.begins_with("part_cells_"):
		_recolor_cells(loaded)
	_png_cache[file] = loaded
	return loaded


## The console face down, made from the face-up painting at three-quarter size
## (still sharper than a phone shows it). The screen, buttons, cross pad and
## speaker are filled with plastic: the colour just around each one, with the
## grain of the plain patch between the buttons. Then the picture is mirrored and
## the card bay, the cell bay and four screw holes are pressed in. Shapes are in
## the face painting's pixels (515 x 403).
static func _console_back() -> Image:
	var face := _load_png("barley_whole.png")
	if face == null:
		return null
	var k := 0.75
	var img: Image = face.duplicate()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(int(face.get_width() * k), int(face.get_height() * k), Image.INTERPOLATE_CUBIC)
	# Rounded boxes (x0, y0, x1, y1, corner); a circle is a box with corner = half its size.
	var shapes := [
		[74, 26, 386, 232, 26], [36, 232, 170, 362, 24], [392, 64, 480, 150, 14],
		[305, 268, 397, 360, 46], [381, 223, 473, 315, 46],
	]
	_plaster(img, shapes, k, Rect2i(176, 236, 124, 116))
	img.flip_x()
	_press_in(img, _scaled(Rect2i(168, 6, 180, 144), k), 14.0 * k, 0.22)
	_fill_round(img, _scaled(Rect2i(186, 14, 144, 16), k), 6.0 * k, Color8(46, 32, 22))
	_press_in(img, _scaled(Rect2i(134, 188, 248, 148), k), 12.0 * k, 0.42)
	for x in [142, 370]:
		_fill_round(img, _scaled(Rect2i(x - 4, 236, 8, 52), k), 3.0 * k, Color8(196, 170, 110))
	for at in SCREWS.values():
		var c := Vector2(at) * Vector2(515.0 / SHELL_PX.x, 403.0 / SHELL_PX.y) * k
		_fill_disc(img, c, 17.0 * k, Color8(150, 118, 80))
		_fill_disc(img, c, 15.0 * k, Color8(224, 206, 170))
		_fill_disc(img, c, 10.0 * k, Color8(44, 30, 20))
	return img


## Covers each rounded box with plain plastic: the colour just around it, with
## the grain of a plain patch (in the painting's own pixels) laid over it.
static func _plaster(img: Image, shapes: Array, k: float, plain: Rect2i) -> void:
	var src: Image = img.duplicate()
	var patch := Rect2i(Vector2i(Vector2(plain.position) * k), Vector2i(Vector2(plain.size) * k))
	var grain_mean := Color(0, 0, 0, 0)
	var n := 0
	for y in range(patch.position.y, patch.end.y, 3):
		for x in range(patch.position.x, patch.end.x, 3):
			grain_mean += src.get_pixel(x, y)
			n += 1
	grain_mean /= float(maxi(n, 1))
	for raw in shapes:
		var b := [raw[0] * k, raw[1] * k, raw[2] * k, raw[3] * k, raw[4] * k]
		var base := _around(src, b, 14.0 * k)
		var feather := 6.0 * k
		for y in range(maxi(0, int(b[1] - 2)), mini(img.get_height(), int(b[3] + 2))):
			for x in range(maxi(0, int(b[0] - 2)), mini(img.get_width(), int(b[2] + 2))):
				var w := clampf((_inside_box(x, y, b) + 3.0 * k) / feather, 0.0, 1.0)
				if w <= 0.0:
					continue
				var tx := posmod(x - patch.position.x, patch.size.x * 2)
				var ty := posmod(y - patch.position.y, patch.size.y * 2)
				if tx >= patch.size.x:
					tx = patch.size.x * 2 - 1 - tx
				if ty >= patch.size.y:
					ty = patch.size.y * 2 - 1 - ty
				var grain: Color = src.get_pixel(patch.position.x + tx, patch.position.y + ty) - grain_mean
				var fill := Color(base.r + grain.r * 0.55, base.g + grain.g * 0.55, base.b + grain.b * 0.55)
				var was := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(was.lerp(fill, w), was.a))


## The inside of the front half, seen from behind once the back shell is off.
## Made from the back shell's inside painting (walls, ribs, screw posts): its
## cell bay and card slot are filled with plain plastic, then the windows for
## the screen, the cross pad and the two buttons are cut through to the front.
## The window spots are HOME's, which are already mirrored for a face-down view.
static func _shell_inside() -> Image:
	var shell := _load_png("part_back_shell.png")
	if shell == null:
		return null
	var k := 0.75
	var img: Image = shell.duplicate()
	img.convert(Image.FORMAT_RGBA8)
	img.resize(int(shell.get_width() * k), int(shell.get_height() * k), Image.INTERPOLATE_CUBIC)
	_plaster(img, [[110, 140, 390, 344, 16], [148, 6, 352, 72, 12]], k, Rect2i(150, 80, 120, 55))
	# From the console painting's pixels to this picture's.
	var s := Vector2(img.get_width(), img.get_height()) / SHELL_PX
	var hole := Color8(34, 27, 22)
	var screen := Vector2(HOME["screen"]) * s
	var win := Vector2(236, 160) * s
	var box := Rect2i(Vector2i(screen - win * 0.5), Vector2i(win))
	_press_in(img, box.grow(int(6 * s.x)), 16.0 * s.x, 0.25)
	_fill_round(img, box, 12.0 * s.x, hole)
	for id in ["dpad", "button_coral", "button_mustard"]:
		var c := Vector2(HOME[id]) * s
		var r := (46.0 if id == "dpad" else 34.0) * s.x
		var ring := Rect2i(Vector2i(c - Vector2(r + 6.0, r + 6.0)), Vector2i(Vector2(r + 6.0, r + 6.0) * 2.0))
		_press_in(img, ring, r + 6.0, 0.25)
		_fill_disc(img, c, r, hole)
	return img


static func _scaled(r: Rect2i, k: float) -> Rect2i:
	return Rect2i(Vector2i(Vector2(r.position) * k), Vector2i(Vector2(r.size) * k))


## The average colour of the plastic just outside a rounded box.
static func _around(img: Image, b: Array, gap: float) -> Color:
	var sum := Color(0, 0, 0, 0)
	var n := 0
	var x0: float = b[0] - gap
	var y0: float = b[1] - gap
	var x1: float = b[2] + gap
	var y1: float = b[3] + gap
	for i in 24:
		var t := float(i) / 24.0
		for p in [Vector2(lerpf(x0, x1, t), y0), Vector2(lerpf(x0, x1, t), y1), Vector2(x0, lerpf(y0, y1, t)), Vector2(x1, lerpf(y0, y1, t))]:
			var q := Vector2i(clampi(int(p.x), 0, img.get_width() - 1), clampi(int(p.y), 0, img.get_height() - 1))
			var c := img.get_pixel(q.x, q.y)
			# Skip ink lines and shadows: only the plain plastic sets the colour.
			if c.a > 0.9 and c.get_luminance() > 0.62:
				sum += c
				n += 1
	return sum / float(maxi(n, 1))


## How far inside a rounded box a pixel is (negative outside).
static func _inside_box(x: int, y: int, b: Array) -> float:
	var r: float = b[4]
	var cx := clampf(float(x), float(b[0]) + r, float(b[2]) - r)
	var cy := clampf(float(y), float(b[1]) + r, float(b[3]) - r)
	return r - Vector2(x, y).distance_to(Vector2(cx, cy))


static func _fill_round(img: Image, box: Rect2i, r: float, col: Color) -> void:
	var b := [box.position.x, box.position.y, box.end.x, box.end.y, r]
	for y in range(box.position.y, box.end.y):
		for x in range(box.position.x, box.end.x):
			var k := clampf(_inside_box(x, y, b) + 0.5, 0.0, 1.0)
			if k > 0.0:
				var was := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(was.lerp(col, k * col.a), was.a))


static func _fill_disc(img: Image, c: Vector2, r: float, col: Color) -> void:
	for y in range(int(c.y - r - 1), int(c.y + r + 2)):
		for x in range(int(c.x - r - 1), int(c.x + r + 2)):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var k := clampf(r - Vector2(x, y).distance_to(c) + 0.5, 0.0, 1.0)
			if k > 0.0:
				var was := img.get_pixel(x, y)
				img.set_pixel(x, y, Color(was.lerp(col, k), was.a))


## A recess pressed into the plastic: darker inside, a shadow under its top and
## left lip, an ink line round it and a pale catch-light outside.
static func _press_in(img: Image, box: Rect2i, r: float, depth: float) -> void:
	var b := [box.position.x, box.position.y, box.end.x, box.end.y, r]
	var shade := Color8(70, 48, 28)
	var ink := Color8(84, 58, 36)
	var light := Color8(255, 246, 222)
	for y in range(box.position.y - 4, box.end.y + 4):
		for x in range(box.position.x - 4, box.end.x + 4):
			if x < 0 or y < 0 or x >= img.get_width() or y >= img.get_height():
				continue
			var d := _inside_box(x, y, b)
			var was := img.get_pixel(x, y)
			var col := was
			if d > 0.0:
				col = col.lerp(shade, depth)
				var lip := minf(float(y - box.position.y), float(x - box.position.x))
				if lip < 9.0:
					col = col.lerp(Color8(40, 26, 14), 0.5 * (1.0 - lip / 9.0))
			if absf(d) < 1.6:
				col = col.lerp(ink, 0.85)
			elif d < 0.0 and d > -4.0:
				col = col.lerp(light, 0.35)
			img.set_pixel(x, y, Color(col, was.a))


## The dialogue card with plain paper patched over its leaf and heart, so menu
## text laid over it never sits on a drawing.
static func _plain_paper() -> Image:
	var card := _load_png("ui_dialogue_card.png")
	if card == null:
		return null
	var src: Image = card.duplicate()
	src.convert(Image.FORMAT_RGBA8)
	var out: Image = src.duplicate()
	out.blit_rect(src, Rect2i(200, 296, 120, 103), Vector2i(30, 296))
	out.blit_rect(src, Rect2i(430, 316, 78, 76), Vector2i(536, 316))
	return out


## The cells were painted in a real battery brand's copper and black. Turn the
## copper band teal and the black body plum, so the pair is a made-up brand.
static func _recolor_cells(img: Image) -> void:
	img.convert(Image.FORMAT_RGBA8)
	var plum := Color8(70, 44, 58)
	for y in img.get_height():
		for x in img.get_width():
			var c := img.get_pixel(x, y)
			if c.a <= 0.0:
				continue
			var h := c.h * 360.0
			if h >= 10.0 and h <= 48.0 and c.s > 0.35 and c.v > 0.235:
				c = Color.from_hsv(160.0 / 360.0, c.s * 0.42, c.v * 0.9, c.a)
			elif c.v < 0.275:
				c = Color(minf(1.0, c.r * 0.6 + plum.r * 0.55), minf(1.0, c.g * 0.6 + plum.g * 0.55), minf(1.0, c.b * 0.6 + plum.b * 0.55), c.a)
			img.set_pixel(x, y, c)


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
