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
var screen_mat: StandardMaterial3D
var screws := {}
var grime := {}
var chips := {}
var sticker: MeshInstance3D
var sticker_ring: MeshInstance3D
var _mats := {}
const Paint01 = preload("res://scripts/paint.gd")
## Smudges on the outside of the back cover, gone once it has been cleaned.
var cover_dirt: Array = []
## True when the cover leaves the model for its own spot on the mat: then it
## vanishes at once and the mat piece carries on, so there is only ever one.
var cover_to_mat := false


func build(p_device: Dictionary) -> void:
	for child in get_children():
		child.queue_free()
	screws.clear()
	grime.clear()
	chips.clear()
	cover_t = 0.0
	cover_dirt.clear()
	device = p_device
	cover_to_mat = false
	for part in device.get("mat_parts", []):
		if part is Dictionary and str(part.get("model_piece", "")) == "cover":
			cover_to_mat = true
	size = Bench3D.size_of(device)
	var pal: Dictionary = device.get("palette", {})
	var body := Color.html(str(pal.get("body", "e07a5f")))
	var accent := Color.html(str(pal.get("accent", "f2cc8f")))
	var screen_col := Color.html(str(pal.get("screen", "2f3d4c")))
	var bz := Bench3D.board_z(device)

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
	var opened: bool = session.shell_open and not session.shell_closed
	if cover_to_mat:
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
		(chip.material_override as StandardMaterial3D).albedo_color = col
	if sticker != null:
		sticker.visible = session.sticker_on or sticker_loose
		sticker.position.z = Bench3D.board_z(device) - (0.05 if session.sticker_on else 0.12)
		sticker_ring.visible = not session.sticker_on
	if screen_mat != null:
		screen_mat.emission_enabled = session.powered
		screen_mat.emission = Color(1.0, 0.85, 0.55)
		screen_mat.emission_energy_multiplier = 1.4


static func _basis_facing(normal: Vector3) -> Basis:
	# Local +Y of the screw points out along the face normal.
	var up := normal.normalized()
	var side := Vector3.RIGHT if absf(up.dot(Vector3.RIGHT)) < 0.9 else Vector3.FORWARD
	var z := side.cross(up).normalized()
	var x := up.cross(z).normalized()
	return Basis(x, up, z)


func _mat(color: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.7
	if color.a < 0.99:
		m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	return m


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
