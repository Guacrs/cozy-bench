extends Node3D

## A modeled gadget built from simple shapes in code: front shell with screen
## and buttons, a back cover held by screws, and the board inside with its
## sockets, dust, chips and badge spot. No model or image files.
## The repair screen calls sync() every frame; all state comes from the session.

const Bench3D = preload("res://scripts/bench3d.gd")

var device: Dictionary
var size := Vector3.ONE
var cover: Node3D
var cover_t := 0.0
var screen_mat: Material
var screws := {}
var grime := {}
var chips := {}
var sticker: MeshInstance3D
var sticker_ring: MeshInstance3D
var _mats := {}
const Paint01 = preload("res://scripts/paint.gd")
## Smudges on the outside of the back cover, gone once it has been cleaned.
var cover_dirt: Array = []
## Other pieces the brick console can lose, and the stains on each of them.
var pieces := {}
var piece_dirt := {}
var trace_gap: MeshInstance3D
## True when the cover leaves the model for its own spot on the mat: then it
## vanishes at once and the mat piece carries on, so there is only ever one.
var cover_to_mat := false
var _ink_shader: Shader
## A file model (a .glb). Procedural gadgets leave this false.
var from_glb := false
var broken_nodes := {}
var fixed_nodes := {}
var body_mat: StandardMaterial3D
var fixed_mat: StandardMaterial3D
var dirty_tex: Texture2D
var clean_tex: Texture2D
var using_clean_albedo := false


func build(p_device: Dictionary) -> void:
	for child in get_children():
		child.queue_free()
	screws.clear()
	grime.clear()
	chips.clear()
	cover_t = 0.0
	cover_dirt.clear()
	pieces.clear()
	piece_dirt.clear()
	trace_gap = null
	device = p_device
	from_glb = false
	broken_nodes = {}
	fixed_nodes = {}
	body_mat = null
	fixed_mat = null
	dirty_tex = null
	clean_tex = null
	using_clean_albedo = false
	cover_to_mat = false
	if Bench3D.is_glb(device):
		_build_glb()
		return
	for part in device.get("mat_parts", []):
		if part is Dictionary and str(part.get("model_piece", "")) == "cover":
			cover_to_mat = true
	size = Bench3D.size_of(device)
	var pal: Dictionary = device.get("palette", {})
	var body := Color.html(str(pal.get("body", "e07a5f")))
	var accent := Color.html(str(pal.get("accent", "f2cc8f")))
	var screen_col := Color.html(str(pal.get("screen", "2f3d4c")))
	var bz := Bench3D.board_z(device)
	if str(device.get("art", "")) == "brick":
		_build_brick(body, accent, screen_col, bz)
		_add_screws()
		return

	# Front shell: from the board back to the face. Bevelled with a slightly
	# smaller lip so the edges catch the light.
	var front_depth := size.z * 0.5 - bz
	_box(self, Vector3(size.x, size.y - 0.12, front_depth), Vector3(0, 0, bz + front_depth * 0.5), body)
	_box(self, Vector3(size.x - 0.12, size.y, front_depth - 0.04), Vector3(0, 0, bz + front_depth * 0.5), body)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			var c := _cyl(self, 0.06, front_depth, Vector3(sx * (size.x * 0.5 - 0.06), sy * (size.y * 0.5 - 0.06), bz + front_depth * 0.5), body, Vector3.FORWARD)
			c.name = "corner"
	# Screen and buttons on the front.
	var screen := _box(self, Vector3(size.x * 0.5, size.y * 0.58, 0.03), Vector3(0, size.y * 0.06, size.z * 0.5 + 0.01), screen_col)
	screen_mat = screen.material_override
	_box(self, Vector3(size.x * 0.56, size.y * 0.66, 0.02), Vector3(0, size.y * 0.06, size.z * 0.5), body.darkened(0.35))
	var dpad_x := -size.x * 0.38
	_box(self, Vector3(0.36, 0.12, 0.06), Vector3(dpad_x, -size.y * 0.05, size.z * 0.5 + 0.02), Color("3a2e26"))
	_box(self, Vector3(0.12, 0.36, 0.06), Vector3(dpad_x, -size.y * 0.05, size.z * 0.5 + 0.02), Color("3a2e26"))
	for i in 2:
		_cyl(self, 0.1, 0.06, Vector3(size.x * 0.34 + i * 0.16, -size.y * 0.02 - i * 0.14, size.z * 0.5 + 0.02), accent, Vector3.FORWARD)
	# Board inside, under the cover.
	_box(self, Vector3(size.x - 0.3, size.y - 0.3, 0.03), Vector3(0, 0, bz - 0.01), Color("2f6b4f"))
	for i in 5:
		var y := -size.y * 0.35 + i * size.y * 0.17
		_box(self, Vector3(size.x * 0.7, 0.02, 0.005), Vector3(0, y, bz - 0.03), Color("c9a25b"))
	var inside: Dictionary = device["model"].get("inside", {})
	var parts := {}
	for part in device.get("parts", []):
		parts[str(part.get("slot", ""))] = str(part.get("id", ""))
	for slot in ["slot_a", "slot_b"]:
		if not inside.has(slot):
			continue
		var p := Bench3D.inside_point(device, slot)
		_box(self, Vector3(0.95, 0.55, 0.03), Vector3(p.x, p.y, bz - 0.03), Color("1b2f28"))
		var chip := _box(self, Vector3(0.8, 0.42, 0.05), Vector3(p.x, p.y, bz - 0.05), Color("b9a17c"))
		for k in 5:
			_box(chip, Vector3(0.05, 0.08, 0.02), Vector3(-0.3 + k * 0.15, 0.23, 0.02), Color("d7b46a"))
			_box(chip, Vector3(0.05, 0.08, 0.02), Vector3(-0.3 + k * 0.15, -0.23, 0.02), Color("d7b46a"))
		chips[slot] = chip
	if inside.has("slot_sticker"):
		var sp := Bench3D.inside_point(device, "slot_sticker")
		sticker_ring = _cyl(self, 0.26, 0.01, Vector3(sp.x, sp.y, bz - 0.035), Color(1, 1, 1, 0.35), Vector3.FORWARD)
		sticker = _cyl(self, 0.22, 0.03, Vector3(sp.x, sp.y, bz - 0.05), Color("f2b950"), Vector3.FORWARD)
		_cyl(sticker, 0.14, 0.02, Vector3(0, -0.02, 0), Color("e07a5f"), Vector3.UP)
	for raw in device.get("grime", []):
		var gid := str(raw)
		if not inside.has(gid):
			continue
		var gp := Bench3D.inside_point(device, gid)
		var holder := Node3D.new()
		holder.position = Vector3(gp.x, gp.y, bz - 0.045)
		add_child(holder)
		for k in 5:
			var off := Vector3(cos(k * 2.1) * 0.13 * (k % 3), sin(k * 2.1) * 0.1 * (k % 3), -k * 0.004)
			_cyl(holder, 0.12 + 0.05 * (k % 2), 0.01, off, Color(0.62, 0.52, 0.38, 0.85), Vector3.FORWARD)
		grime[gid] = holder

	# Back cover, as one piece that lifts away.
	cover = Node3D.new()
	cover.position = Vector3(0, 0, bz - (size.z * 0.5 + bz) * 0.5 - 0.005)
	add_child(cover)
	var cover_depth := bz + size.z * 0.5
	_box(cover, Vector3(size.x - 0.04, size.y - 0.04, cover_depth), Vector3.ZERO, body.darkened(0.12))
	_box(cover, Vector3(size.x * 0.6, size.y * 0.4, 0.01), Vector3(0, -size.y * 0.1, -cover_depth * 0.5 - 0.005), body.darkened(0.2))
	for i in 4:
		_box(cover, Vector3(0.5, 0.04, 0.01), Vector3(size.x * 0.2, size.y * 0.25 - i * 0.08, -cover_depth * 0.5 - 0.006), body.darkened(0.3))
	for part in device.get("clean_parts", []):
		if part is Dictionary and str(part.get("id", "")) == "back_cover":
			for k in 7:
				var at := Vector3((Paint01.hash01(k * 13) - 0.5) * size.x * 0.8, (Paint01.hash01(k * 29) - 0.5) * size.y * 0.75, -cover_depth * 0.5 - 0.008)
				var r := 0.08 + 0.1 * Paint01.hash01(k * 7)
				cover_dirt.append(_cyl(cover, r, 0.004, at, Color(0.5, 0.4, 0.28), Vector3.FORWARD))

	_add_screws()


func _add_screws() -> void:
	for raw in device.get("screws", []):
		var sid := str(raw)
		var spec := Bench3D.screw_spec(device, sid)
		var normal := Bench3D.normal_of(str(spec.get("face", "back")))
		var holder := Node3D.new()
		holder.position = Bench3D.screw_point(device, sid)
		holder.basis = _basis_facing(normal)
		var on_cover: bool = str(spec.get("face", "")) == "back"
		add_child(holder)
		var head := Node3D.new()
		holder.add_child(head)
		_cyl(head, 0.11, 0.05, Vector3(0, 0.02, 0), Color("cfc8be"), Vector3.UP)
		var torx: bool = str(device.get("screw_heads", {}).get(sid, device.get("screw_head", "phillips"))) == "torx"
		if torx:
			for k in 3:
				var bar := _box(head, Vector3(0.12, 0.02, 0.03), Vector3(0, 0.05, 0), Color("6d6660"))
				bar.rotation.y = k * PI / 3.0
		else:
			_box(head, Vector3(0.14, 0.02, 0.025), Vector3(0, 0.05, 0), Color("6d6660"))
			_box(head, Vector3(0.025, 0.02, 0.14), Vector3(0, 0.05, 0), Color("6d6660"))
		var hole := _cyl(holder, 0.06, 0.01, Vector3(0, -0.002, 0), Color("1b1612"), Vector3.UP)
		screws[sid] = {"holder": holder, "head": head, "hole": hole, "on_cover": on_cover}


## Puts every piece where the session says it is. twist holds how far each
## screw has turned (radians); seated lists screws set back in their holes.
func sync(session, twist: Dictionary, seated: Dictionary, dirt: Dictionary, readings: Dictionary, sticker_loose: bool, delta: float, needed_turn: float) -> void:
	if from_glb:
		_sync_glb(session)
		return
	var opened: bool = session.shell_open and not session.shell_closed
	if cover_to_mat:
		# The shell leaves as soon as its own piece is pried, even if more
		# pieces are still waiting their turn.
		opened = _away(session, "back_cover")
		cover_t = 1.0 if opened else 0.0
	else:
		cover_t = move_toward(cover_t, 1.0 if opened else 0.0, delta * 2.6)
	var cover_clean: bool = session.grime_done.get("back_cover", false)
	for smudge in cover_dirt:
		smudge.visible = not cover_clean
	var e := cover_t * cover_t * (3.0 - 2.0 * cover_t)
	var base_z: float = Bench3D.board_z(device) - (size.z * 0.5 + Bench3D.board_z(device)) * 0.5 - 0.005
	cover.position = Vector3(size.x * 1.25 * e, size.y * 0.15 * sin(e * PI), base_z - 0.9 * sin(e * PI * 0.5))
	cover.rotation = Vector3(0, 0, -0.25 * e)
	cover.visible = cover_t < 0.98
	for sid in screws.keys():
		var entry: Dictionary = screws[sid]
		var holder: Node3D = entry["holder"]
		var head: Node3D = entry["head"]
		var turned := float(twist.get(sid, 0.0))
		var k := clampf(absf(turned) / needed_turn, 0.0, 1.0)
		var out: bool = session.screws_out.get(sid, false)
		var back_in: bool = session.screws_in.get(sid, false)
		var showing := (not out) or back_in or seated.has(sid)
		head.visible = showing
		if not out:
			head.position.y = 0.1 * k
		elif back_in:
			head.position.y = 0.0
		else:
			head.position.y = 0.1 * (1.0 - k)
		# Seen from the front of the screw: counterclockwise out, clockwise in.
		head.rotation.y = turned if not out else -turned
		# Screws in the cover ride along with it.
		if entry["on_cover"]:
			holder.visible = cover_t < 0.02
	var clean_done := true
	for flag in session.grime_done.values():
		if not flag:
			clean_done = false
			break
	for gid in grime.keys():
		var g: Node3D = grime[gid]
		var amount := clampf(float(dirt.get(gid, 1.0)), 0.0, 1.0)
		g.visible = not clean_done
		g.scale = Vector3.ONE * (0.5 + 0.5 * amount)
	for slot in chips.keys():
		var chip: MeshInstance3D = chips[slot]
		var part: Dictionary = session.part_in(slot)
		var pid := str(part.get("id", ""))
		var faulty := bool(part.get("faulty", false))
		var col := Color("b9a17c")
		if faulty and session.installed.get(pid, false):
			col = Color("f2cc8f")
		elif readings.get(slot, "") == "dead":
			col = Color("6f5048")
		elif readings.get(slot, "") == "ok":
			col = Color("c9b48a")
		chip.visible = not (faulty and session.broken_out.get(pid, false) and not session.installed.get(pid, false))
		_set_albedo(chip, col)
	for id in pieces.keys():
		var node: Node3D = pieces[id]
		node.visible = not _away(session, str(id))
	for id in piece_dirt.keys():
		var show_dirt: bool = not bool(session.grime_done.get(str(id), false))
		var parent_on := true
		if pieces.has(id):
			parent_on = (pieces[id] as Node3D).visible
		for smudge in piece_dirt[id]:
			(smudge as Node3D).visible = show_dirt and parent_on
	if trace_gap != null:
		var sealed := true
		for flag in session.lines_done.values():
			if not flag:
				sealed = false
				break
		var board_on := true
		if pieces.has("board"):
			board_on = (pieces["board"] as Node3D).visible
		trace_gap.visible = (not sealed) and board_on and not session.lines_done.is_empty()
	if sticker != null:
		sticker.visible = session.sticker_on or sticker_loose
		sticker.position.z = Bench3D.board_z(device) - (0.05 if session.sticker_on else 0.12)
		sticker_ring.visible = not session.sticker_on
	if screen_mat is ShaderMaterial:
		(screen_mat as ShaderMaterial).set_shader_parameter("glow", 1.25 if session.powered else 0.0)
	elif screen_mat is StandardMaterial3D:
		var plain := screen_mat as StandardMaterial3D
		plain.emission_enabled = session.powered
		plain.emission = Color(0.62, 0.86, 0.42)
		plain.emission_energy_multiplier = 1.25


static func _basis_facing(normal: Vector3) -> Basis:
	# Local +Y of the screw points out along the face normal.
	var up := normal.normalized()
	var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var z := side.cross(up).normalized()
	var x := up.cross(z).normalized()
	return Basis(x, up, z)


func _mat(color: Color) -> Material:
	if _ink_shader == null:
		_ink_shader = load("res://shaders/ink_wash.gdshader")
	if _ink_shader != null:
		var ink := ShaderMaterial.new()
		ink.shader = _ink_shader
		ink.set_shader_parameter("albedo", color)
		ink.set_shader_parameter("ink_strength", 0.7)
		return ink
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.92
	if color.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


func _set_albedo(mi: MeshInstance3D, color: Color) -> void:
	var mat := mi.material_override
	if mat is ShaderMaterial:
		(mat as ShaderMaterial).set_shader_parameter("albedo", color)
	elif mat is StandardMaterial3D:
		(mat as StandardMaterial3D).albedo_color = color


func _away(session, id: String) -> bool:
	if not session.panels_off.has(id):
		return false
	return bool(session.panels_off[id]) and not bool(session.panels_back.get(id, false))


func _smudges(parent: Node3D, id: String, count: int, origin: Vector3, spread: Vector2, stain: Color = Color(0.45, 0.34, 0.22)) -> void:
	var list: Array = []
	var seed := id.hash()
	for k in count:
		var at := origin + Vector3((Paint01.hash01(seed + k * 17) - 0.5) * spread.x, (Paint01.hash01(seed + k * 29) - 0.5) * spread.y, 0.012)
		list.append(_cyl(parent, 0.045 + 0.07 * Paint01.hash01(seed + k * 3), 0.008, at, stain, Vector3.FORWARD))
	piece_dirt[id] = list


## A rounded pocket console. The window is wide, the two buttons stack, and the
## story card leaves through the bottom, so it is not a copy of any real handheld.
func _build_brick(body: Color, accent: Color, screen_col: Color, bz: float) -> void:
	var ivory := body
	var ink := Color("3a2a22")
	var front_d := size.z * 0.62
	_box(self, Vector3(size.x * 0.9, size.y * 0.82, front_d), Vector3(0, 0, bz + front_d * 0.35), ivory)
	for sx in [-1, 1]:
		for sy in [-1, 1]:
			_cyl(self, 0.22, front_d * 0.9, Vector3(sx * (size.x * 0.36), sy * (size.y * 0.26), bz + front_d * 0.32), ivory.darkened(0.04), Vector3.FORWARD)
	# Dark seats, visible once a piece has left. The window sits left of center.
	var win := Vector3(-size.x * 0.1, size.y * 0.12, 0)
	_box(self, Vector3(size.x * 0.46, size.y * 0.34, 0.02), win + Vector3(0, 0, size.z * 0.5 - 0.01), ink.lightened(0.08))
	_box(self, Vector3(0.5, 0.5, 0.02), Vector3(-size.x * 0.32, -size.y * 0.22, size.z * 0.5 - 0.01), ink)
	_cyl(self, 0.16, 0.02, Vector3(size.x * 0.3, -size.y * 0.02, size.z * 0.5 - 0.01), ink, Vector3.FORWARD)
	_cyl(self, 0.16, 0.02, Vector3(size.x * 0.3, -size.y * 0.28, size.z * 0.5 - 0.01), ink, Vector3.FORWARD)

	var screen_root := Node3D.new()
	add_child(screen_root)
	pieces["screen"] = screen_root
	var win_at := Vector3(-size.x * 0.1, size.y * 0.12, 0)
	_box(screen_root, Vector3(size.x * 0.5, size.y * 0.4, 0.05), win_at + Vector3(0, 0, size.z * 0.5 + 0.02), Color("5c5348"))
	var glass := _box(screen_root, Vector3(size.x * 0.4, size.y * 0.26, 0.03), win_at + Vector3(0, 0, size.z * 0.5 + 0.05), screen_col)
	screen_mat = glass.material_override
	_smudges(screen_root, "screen", 2, win_at + Vector3(size.x * 0.12, -size.y * 0.05, size.z * 0.5 + 0.08), Vector2(0.16, 0.06))

	var buttons := Node3D.new()
	add_child(buttons)
	pieces["buttons"] = buttons
	var dpad := Vector3(-size.x * 0.32, -size.y * 0.22, size.z * 0.5 + 0.04)
	_box(buttons, Vector3(0.46, 0.15, 0.05), dpad, Color("3c3834"))
	_box(buttons, Vector3(0.15, 0.46, 0.05), dpad, Color("3c3834"))
	_cyl(buttons, 0.08, 0.03, dpad + Vector3(0, 0, 0.03), Color("2a2622"), Vector3.FORWARD)
	# Two round buttons stacked on the right edge, one coral and one mustard.
	_cyl(buttons, 0.15, 0.06, Vector3(size.x * 0.3, -size.y * 0.02, size.z * 0.5 + 0.05), Color("e07a5f"), Vector3.FORWARD)
	_cyl(buttons, 0.15, 0.06, Vector3(size.x * 0.3, -size.y * 0.28, size.z * 0.5 + 0.05), accent, Vector3.FORWARD)
	_smudges(buttons, "buttons", 4, Vector3(size.x * 0.05, -size.y * 0.16, size.z * 0.5 + 0.1), Vector2(size.x * 0.5, 0.4))

	# A short row of holes beside the window, not a corner grille.
	var sp := Vector3(size.x * 0.22, size.y * 0.14, size.z * 0.5 + 0.015)
	for i in 5:
		_cyl(self, 0.03, 0.02, sp + Vector3(float(i) * 0.1, 0, 0), ink, Vector3.FORWARD)

	var cart := Node3D.new()
	add_child(cart)
	pieces["cartridge"] = cart
	_box(cart, Vector3(0.9, 0.26, 0.16), Vector3(0, -size.y * 0.52, 0.02), Color("d9c7a6"))
	_box(cart, Vector3(0.52, 0.08, 0.02), Vector3(0, -size.y * 0.52, 0.11), Color("f3e6c8"))
	_box(cart, Vector3(0.7, 0.035, 0.02), Vector3(0, -size.y * 0.46, 0.0), Color("c45c4a"))
	_smudges(cart, "cartridge", 4, Vector3(0, -size.y * 0.52, 0.12), Vector2(0.7, 0.16))

	var board := Node3D.new()
	add_child(board)
	pieces["board"] = board
	_box(board, Vector3(size.x * 0.78, size.y * 0.7, 0.04), Vector3(0, 0.05, bz), Color("2f6b4f"))
	for i in 4:
		var y := -size.y * 0.18 + float(i) * 0.16
		_box(board, Vector3(size.x * 0.48, 0.018, 0.008), Vector3(0, y, bz - 0.03), Color("c9a25b"))
	trace_gap = _box(board, Vector3(0.18, 0.05, 0.012), Vector3(0.12, 0.02, bz - 0.034), Color("14261e"))
	var inside: Dictionary = device["model"].get("inside", {})
	if inside.has("slot_a"):
		var p := Bench3D.inside_point(device, "slot_a")
		var chip := _box(board, Vector3(0.5, 0.28, 0.05), Vector3(p.x, p.y, bz - 0.05), Color("b9a17c"))
		chips["slot_a"] = chip
	_smudges(board, "board", 6, Vector3(0, 0.05, bz - 0.04), Vector2(size.x * 0.5, size.y * 0.4), Color(0.42, 0.55, 0.3))
	for raw in device.get("grime", []):
		var gid := str(raw)
		if not inside.has(gid):
			continue
		var gp := Bench3D.inside_point(device, gid)
		var holder := Node3D.new()
		holder.position = Vector3(gp.x, gp.y, bz - 0.045)
		add_child(holder)
		for k in 5:
			var off := Vector3(cos(k * 2.1) * 0.1 * (k % 3), sin(k * 2.1) * 0.08 * (k % 3), -k * 0.004)
			_cyl(holder, 0.1 + 0.04 * (k % 2), 0.01, off, Color(0.45, 0.55, 0.28, 0.8), Vector3.FORWARD)
		grime[gid] = holder

	var cells := Node3D.new()
	add_child(cells)
	pieces["batteries"] = cells
	for side in [-1.0, 1.0]:
		var at := Vector3(side * 0.22, -size.y * 0.18, bz - 0.06)
		_cyl(cells, 0.1, 0.62, at, Color("d9d3c6"), Vector3.UP)
		_cyl(cells, 0.11, 0.1, at + Vector3(0, 0.28, 0), Color("c9843a"), Vector3.UP)
	_smudges(cells, "batteries", 5, Vector3(0, -size.y * 0.18, bz), Vector2(0.55, 0.35), Color(0.38, 0.58, 0.26))

	var door := Node3D.new()
	add_child(door)
	pieces["battery_door"] = door
	_box(door, Vector3(1.05, 0.78, 0.05), Vector3(0, -size.y * 0.16, -size.z * 0.5 - 0.02), Color("d4cbb8"))
	_cyl(door, 0.07, 0.02, Vector3(0, -size.y * 0.16 + 0.26, -size.z * 0.5 - 0.05), Color("8a8178"), Vector3.FORWARD)
	_smudges(door, "battery_door", 4, Vector3(0, -size.y * 0.16, -size.z * 0.5 - 0.06), Vector2(0.7, 0.45))

	cover = Node3D.new()
	add_child(cover)
	# Local to the cover node. sync() parks that node on the back face.
	var plate := ivory.darkened(0.08)
	var sx := size.x * 0.98
	var sy := size.y * 0.98
	_box(cover, Vector3(sx, sy * 0.4, 0.08), Vector3(0, sy * 0.3, -0.04), plate)
	_box(cover, Vector3(sx, sy * 0.2, 0.08), Vector3(0, -sy * 0.4, -0.04), plate)
	_box(cover, Vector3(sx * 0.2, sy * 0.42, 0.08), Vector3(-sx * 0.4, -size.y * 0.02, -0.04), plate)
	_box(cover, Vector3(sx * 0.2, sy * 0.42, 0.08), Vector3(sx * 0.4, -size.y * 0.02, -0.04), plate)
	for k in 6:
		var at := Vector3((Paint01.hash01(k * 13) - 0.5) * sx * 0.7, sy * 0.22, -0.09)
		cover_dirt.append(_cyl(cover, 0.05 + 0.05 * Paint01.hash01(k * 7), 0.008, at, Color(0.45, 0.36, 0.24), Vector3.FORWARD))


func _box(parent: Node3D, box: Vector3, at: Vector3, color: Color) -> MeshInstance3D:
	var mesh := BoxMesh.new()
	mesh.size = box
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	mi.material_override = _mat(color)
	parent.add_child(mi)
	return mi


## A cylinder whose axis points along `axis` (UP is Godot's default).
func _cyl(parent: Node3D, radius: float, height: float, at: Vector3, color: Color, axis: Vector3) -> MeshInstance3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = radius
	mesh.bottom_radius = radius
	mesh.height = height
	mesh.radial_segments = 20
	mesh.rings = 1
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.position = at
	if axis != Vector3.UP:
		mi.rotation.x = PI * 0.5
	mi.material_override = _mat(color)
	parent.add_child(mi)
	return mi


## A real glTF gadget. Each child mesh keeps the pivot it was exported with.
## Textures are PNG sidecars, not the images inside the file: the slim release
## template cannot decode the WebP that Godot would pack from an imported PNG.
func _build_glb() -> void:
	from_glb = true
	var model: Dictionary = device.get("model", {})
	var scale := Bench3D.model_scale(device)
	var tex: Dictionary = model.get("textures", {})
	dirty_tex = _png_tex(str(tex.get("dirty", "")))
	clean_tex = _png_tex(str(tex.get("clean", "")))
	var normal := _png_tex(str(tex.get("normal", "")))
	var orm := _png_tex(str(tex.get("orm", "")))
	var fixed_albedo := _png_tex(str(tex.get("fixed", "")))
	body_mat = _lit_mat(dirty_tex, normal, orm)
	fixed_mat = _lit_mat(fixed_albedo, normal, orm)
	var broken := _instance_glb(str(model.get("glb", "")), scale)
	if broken != null:
		_collect_meshes(broken, broken_nodes)
		for node_name in broken_nodes.keys():
			(broken_nodes[node_name] as MeshInstance3D).material_override = body_mat
	var fixed := _instance_glb(str(model.get("fixed", "")), scale)
	if fixed != null:
		var found := {}
		_collect_meshes(fixed, found)
		for node_name in ["toaster_lever", "toaster_knob", "toaster_cord"]:
			if not found.has(node_name):
				continue
			var mesh := found[node_name] as MeshInstance3D
			mesh.material_override = fixed_mat
			mesh.visible = false
			fixed_nodes[node_name] = mesh
		for node_name in found.keys():
			if not fixed_nodes.has(node_name):
				(found[node_name] as MeshInstance3D).visible = false


func _instance_glb(path: String, scale: float) -> Node3D:
	if path.is_empty() or not ResourceLoader.exists(path):
		push_error("toaster model missing: %s" % path)
		return null
	var packed = load(path)
	if not packed is PackedScene:
		push_error("toaster model did not import: %s" % path)
		return null
	var root := (packed as PackedScene).instantiate() as Node3D
	if root == null:
		return null
	root.scale = Vector3.ONE * scale
	add_child(root)
	return root


func _collect_meshes(node: Node, into: Dictionary) -> void:
	if node is MeshInstance3D and str(node.name).begins_with("toaster_"):
		into[str(node.name)] = node
	for child in node.get_children():
		_collect_meshes(child, into)


func _png_tex(path: String) -> Texture2D:
	if path.is_empty():
		return null
	var bytes := FileAccess.get_file_as_bytes(path)
	var image := Image.new()
	if bytes.is_empty() or image.load_png_from_buffer(bytes) != OK:
		push_error("toaster texture is not a PNG: %s" % path)
		return null
	return ImageTexture.create_from_image(image)


## Lit quilted metal. The ink-wash shader has no texture slot, so the painted
## atlas stays on a compatibility material and the view raises the ambient light.
func _lit_mat(albedo: Texture2D, normal: Texture2D, orm: Texture2D) -> StandardMaterial3D:
	var mat := StandardMaterial3D.new()
	mat.albedo_texture = albedo
	mat.albedo_color = Color.WHITE
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	if normal != null:
		mat.normal_enabled = true
		mat.normal_texture = normal
	if orm != null:
		mat.metallic = 1.0
		mat.metallic_texture = orm
		mat.metallic_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_BLUE
		mat.roughness = 1.0
		mat.roughness_texture = orm
		mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
		mat.ao_enabled = true
		mat.ao_light_affect = 0.35
		mat.ao_texture = orm
		mat.ao_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_RED
	return mat


func _sync_glb(session) -> void:
	var clean := _glb_clean(session)
	using_clean_albedo = clean
	if body_mat != null and clean and clean_tex != null:
		body_mat.albedo_texture = clean_tex
	elif body_mat != null and dirty_tex != null:
		body_mat.albedo_texture = dirty_tex
	for node_name in broken_nodes.keys():
		var id := _piece_id(str(node_name))
		var show := _piece_showing(session, id, str(node_name))
		var mend := show and _piece_mended(session, id)
		(broken_nodes[node_name] as MeshInstance3D).visible = show and not mend
		if fixed_nodes.has(node_name):
			(fixed_nodes[node_name] as MeshInstance3D).visible = mend


func _glb_clean(session) -> bool:
	if session.grime_done.is_empty():
		return false
	for flag in session.grime_done.values():
		if not flag:
			return false
	return true


func _piece_id(node_name: String) -> String:
	if node_name.begins_with("toaster_screw_"):
		return node_name.trim_prefix("toaster_screw_")
	return node_name.trim_prefix("toaster_")


func _piece_showing(session, id: String, node_name: String) -> bool:
	if node_name.begins_with("toaster_screw_"):
		var out: bool = session.screws_out.get(id, false)
		var back: bool = session.screws_in.get(id, false)
		return (not out) or back
	return not session.panels_off.get(id, false) or session.panels_back.get(id, false)


## The bent lever and loose knob show the fixed mesh once a new one is in.
## The frayed cord is mended as it goes back on (the tray only holds two parts).
func _piece_mended(session, id: String) -> bool:
	if id == "cord":
		return bool(session.panels_back.get("cord", false))
	if id == "lever" or id == "knob":
		return bool(session.installed.get(id, false))
	return false
