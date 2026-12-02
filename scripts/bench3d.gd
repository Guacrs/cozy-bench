extends RefCounted

## Pure math for the 3D bench: where each piece of a modeled gadget sits, how it
## projects onto the screen for a given orientation, and whether it faces the
## player. The 3D screen, the validator and the tests all use this, so what the
## tests touch is exactly what the camera shows.

## The 3D view of the bench, in screen pixels: the top of the portrait mat,
## above the spots where removed parts land.
const VIEW := Rect2(24, 144, 672, 460)
const CAM_DIST := 6.0
const FOV := 40.0
## A touchable piece's hit radius in model units, and the screen floor (72 px wide).
const HIT_UNITS := 0.34
const MIN_HIT_PX := 36.0
const LID_HIT_UNITS := 0.9
## How squarely a face must point at the camera before its pieces can be touched.
const FACING := 0.35
## Drag pixels to radians when spinning the gadget.
const SPIN_PER_PX := 0.011
const FACES := ["front", "back", "top", "bottom", "left", "right"]
const INSIDE_KEYS := ["slot_a", "slot_b", "slot_sticker"]
## Layers the 3D bench can show today. Others still use the 2D bench.
const SUPPORTED_STEPS := ["unscrew", "open_shell", "clean", "diagnose", "swap_parts", "solder", "place_sticker", "close_shell", "rescrew", "power_on"]


static func has_model(device: Dictionary) -> bool:
	return device.get("model", null) is Dictionary


static func size_of(device: Dictionary) -> Vector3:
	var s: Array = device["model"].get("size", [3.4, 2.0, 0.6])
	return Vector3(float(s[0]), float(s[1]), float(s[2]))


static func normal_of(face: String) -> Vector3:
	match face:
		"front":
			return Vector3(0, 0, 1)
		"back":
			return Vector3(0, 0, -1)
		"top":
			return Vector3(0, 1, 0)
		"bottom":
			return Vector3(0, -1, 0)
		"left":
			return Vector3(-1, 0, 0)
		"right":
			return Vector3(1, 0, 0)
	return Vector3(0, 0, 1)


## A point on a face, given as [u, v] the way the player sees that face when it
## is turned toward them (u to the right, v up).
static func face_point(device: Dictionary, face: String, at: Array) -> Vector3:
	var s := size_of(device)
	var u := float(at[0])
	var v := float(at[1])
	match face:
		"front":
			return Vector3(u, v, s.z * 0.5)
		"back":
			return Vector3(-u, v, -s.z * 0.5)
		"top":
			return Vector3(u, s.y * 0.5, -v)
		"bottom":
			return Vector3(u, -s.y * 0.5, v)
		"left":
			return Vector3(-s.x * 0.5, v, -u)
		"right":
			return Vector3(s.x * 0.5, v, u)
	return Vector3.ZERO


## The board surface under the back cover, facing out the back.
static func board_z(device: Dictionary) -> float:
	return -size_of(device).z * 0.5 + 0.1


static func inside_point(device: Dictionary, key: String) -> Vector3:
	var at: Array = device["model"].get("inside", {}).get(key, [0, 0])
	return Vector3(-float(at[0]), float(at[1]), board_z(device) - 0.05)


static func screw_spec(device: Dictionary, id: String) -> Dictionary:
	return device["model"].get("screws", {}).get(id, {"face": "back", "at": [0, 0]})


static func screw_point(device: Dictionary, id: String) -> Vector3:
	var spec := screw_spec(device, id)
	return face_point(device, str(spec.get("face", "back")), spec.get("at", [0, 0]))


## The orientation that turns a face squarely toward the camera.
static func showcase(face: String) -> Basis:
	match face:
		"back":
			return Basis(Vector3.UP, PI)
		"top":
			return Basis(Vector3.RIGHT, PI * 0.5)
		"bottom":
			return Basis(Vector3.RIGHT, -PI * 0.5)
		"left":
			return Basis(Vector3.UP, PI * 0.5)
		"right":
			return Basis(Vector3.UP, -PI * 0.5)
	return Basis.IDENTITY


## How the gadget rests when it arrives: front up, turned a little so it
## reads as a solid object.
static func rest() -> Basis:
	return (Basis(Vector3.UP, 0.32) * Basis(Vector3.RIGHT, -0.28)).orthonormalized()


static func spin(orient: Basis, delta: Vector2) -> Basis:
	var b := Basis(Vector3.UP, delta.x * SPIN_PER_PX) * Basis(Vector3.RIGHT, delta.y * SPIN_PER_PX) * orient
	return b.orthonormalized()


static func focal(view: Rect2) -> float:
	return (view.size.y * 0.5) / tan(deg_to_rad(FOV) * 0.5)


## Screen position (x, y) and camera distance (z) of a model-space point.
static func project(orient: Basis, local: Vector3, view: Rect2 = VIEW) -> Vector3:
	var w := orient * local
	var depth := CAM_DIST - w.z
	var f := focal(view)
	var c := view.get_center()
	return Vector3(c.x + w.x / depth * f, c.y - w.y / depth * f, depth)


static func faces_camera(orient: Basis, local: Vector3, normal: Vector3) -> bool:
	var w := orient * local
	var to_cam := (Vector3(0, 0, CAM_DIST) - w).normalized()
	return (orient * normal).dot(to_cam) > FACING


static func radius_px(depth: float, units: float, view: Rect2 = VIEW) -> float:
	return maxf(MIN_HIT_PX, units / depth * focal(view))


## Every piece the current step can use, with where it shows on screen and
## whether it is turned toward the player. Hidden pieces are still listed so
## the screen can say "turn it over".
static func targets(device: Dictionary, session, orient: Basis, seated: Dictionary, view: Rect2 = VIEW) -> Array:
	var out: Array = []
	var step: String = session.current_step()
	var opened: bool = session.shell_open and not session.shell_closed
	match step:
		"unscrew", "rescrew":
			for raw in device.get("screws", []):
				var id := str(raw)
				var gone: bool = session.screws_out.get(id, false) if step == "unscrew" else (session.screws_in.get(id, false) or not seated.has(id))
				if gone:
					continue
				var spec := screw_spec(device, id)
				out.append(_entry("screw_%s" % id, screw_point(device, id), normal_of(str(spec.get("face", "back"))), HIT_UNITS, orient, view, true))
		"open_shell", "close_shell":
			var s := size_of(device)
			out.append(_entry("shell", Vector3(0, 0, -s.z * 0.5), Vector3(0, 0, -1), LID_HIT_UNITS, orient, view, true))
		"clean":
			for raw in device.get("grime", []):
				var id := str(raw)
				if not session.grime_done.get(id, false):
					out.append(_entry("grime_%s" % id, inside_point(device, id), Vector3(0, 0, -1), HIT_UNITS, orient, view, opened))
		"diagnose":
			for slot in session.sockets():
				if not session.tested.get(slot, false):
					out.append(_entry("probe_%s" % slot, inside_point(device, slot), Vector3(0, 0, -1), HIT_UNITS, orient, view, opened))
		"swap_parts":
			for part in device.get("parts", []):
				var pid := str(part.get("id", ""))
				if not session.broken_out.get(pid, false):
					out.append(_entry("broken_%s" % pid, inside_point(device, str(part.get("slot", ""))), Vector3(0, 0, -1), HIT_UNITS, orient, view, opened))
				elif not session.installed.get(pid, false):
					out.append(_entry("slot_for_%s" % pid, inside_point(device, str(part.get("slot", ""))), Vector3(0, 0, -1), HIT_UNITS, orient, view, opened))
		"place_sticker":
			out.append(_entry("sticker_spot", inside_point(device, "slot_sticker"), Vector3(0, 0, -1), HIT_UNITS, orient, view, opened))
	return out


static func _entry(id: String, local: Vector3, normal: Vector3, units: float, orient: Basis, view: Rect2, reachable: bool) -> Dictionary:
	var p := project(orient, local, view)
	var on_screen := view.has_point(Vector2(p.x, p.y))
	return {
		"id": id,
		"center": Vector2(p.x, p.y),
		"radius": radius_px(p.z, units, view),
		"local": local,
		"normal": normal,
		"visible": reachable and on_screen and faces_camera(orient, local, normal),
	}


## The nearest visible target under a finger, or {}.
static func hit(list: Array, point: Vector2) -> Dictionary:
	var best: Dictionary = {}
	var best_d := INF
	for t in list:
		if not t["visible"]:
			continue
		var d: float = point.distance_to(t["center"])
		if d <= float(t["radius"]) and d < best_d:
			best = t
			best_d = d
	return best


static func find(list: Array, id: String) -> Dictionary:
	for t in list:
		if str(t["id"]) == id:
			return t
	return {}


## Data checks for a modeled gadget. Every piece must be on a real face, big
## enough to touch (72 px) once its face is turned to the player, fully on the
## bench, and clear of the other pieces it is touched alongside.
static func validate(device: Dictionary, steps: Array) -> PackedStringArray:
	var errors := PackedStringArray()
	if not has_model(device):
		return errors
	var id := str(device.get("id", ""))
	var model: Dictionary = device["model"]
	var size: Array = model.get("size", [])
	if size.size() != 3:
		errors.append("%s model size needs width, height and depth" % id)
		return errors
	for v in size:
		if float(v) < 0.4 or float(v) > 4.0:
			errors.append("%s model size %s is outside 0.4 to 4 units" % [id, str(v)])
	var s := size_of(device)
	var session = load("res://scripts/repair_session.gd").new(device, steps)
	for step in session.active_steps():
		if not SUPPORTED_STEPS.has(step):
			errors.append("%s uses the %s layer, which the 3D bench cannot show yet" % [id, step])
	if not FileAccess.file_exists("res://scripts/repair_view_3d.gd"):
		errors.append("the 3D bench script is missing")

	# Screws: on a real face, inside its edges, big enough and apart once turned to the player.
	var by_face := {}
	for raw in device.get("screws", []):
		var sid := str(raw)
		var spec = model.get("screws", {}).get(sid, null)
		if not (spec is Dictionary):
			errors.append("%s screw %s has no spot on the model" % [id, sid])
			continue
		var face := str(spec.get("face", ""))
		if not FACES.has(face):
			errors.append("%s screw %s is on an unknown face %s" % [id, sid, face])
			continue
		var at: Array = spec.get("at", [])
		if at.size() != 2:
			errors.append("%s screw %s needs [u, v] on its face" % [id, sid])
			continue
		var half := _face_half(s, face)
		if absf(float(at[0])) > half.x - 0.15 or absf(float(at[1])) > half.y - 0.15:
			errors.append("%s screw %s hangs off the edge of the %s face" % [id, sid, face])
		if not by_face.has(face):
			by_face[face] = []
		by_face[face].append(screw_point(device, sid))
	for face in by_face.keys():
		_check_group(errors, by_face[face], normal_of(face), showcase(face), HIT_UNITS, "%s %s-face screws" % [id, face])
	if by_face.keys().size() < 2:
		errors.append("%s hides all its screws on one face; spread them so turning it over matters" % id)

	# Inside: sockets, sticker spot and dust on the board, read from the back.
	var inside: Dictionary = model.get("inside", {})
	var needed: Array = []
	for part in device.get("parts", []):
		needed.append(str(part.get("slot", "")))
	if device.get("healthy", null) is Dictionary:
		needed.append(str(device["healthy"].get("slot", "")))
	if device.get("sticker", null) is Dictionary:
		needed.append("slot_sticker")
	var grime: Array = []
	for g in device.get("grime", []):
		grime.append(str(g))
	for key in needed + grime:
		var at = inside.get(key, null)
		if not (at is Array) or at.size() != 2:
			errors.append("%s has no inside spot for %s" % [id, key])
			continue
		if absf(float(at[0])) > s.x * 0.5 - 0.3 or absf(float(at[1])) > s.y * 0.5 - 0.3:
			errors.append("%s inside spot %s is off the board" % [id, key])
	if not errors.is_empty():
		return errors
	var parts_pts: Array = []
	for key in needed:
		parts_pts.append(inside_point(device, key))
	_check_group(errors, parts_pts, Vector3(0, 0, -1), showcase("back"), HIT_UNITS, "%s sockets" % id)
	var grime_pts: Array = []
	for key in grime:
		grime_pts.append(inside_point(device, key))
	_check_group(errors, grime_pts, Vector3(0, 0, -1), showcase("back"), HIT_UNITS, "%s dust" % id)
	_check_group(errors, [Vector3(0, 0, -s.z * 0.5)], Vector3(0, 0, -1), showcase("back"), LID_HIT_UNITS, "%s back cover" % id)
	return errors


static func _face_half(s: Vector3, face: String) -> Vector2:
	match face:
		"front", "back":
			return Vector2(s.x, s.y) * 0.5
		"top", "bottom":
			return Vector2(s.x, s.z) * 0.5
	return Vector2(s.z, s.y) * 0.5


static func _check_group(errors: PackedStringArray, points: Array, normal: Vector3, orient: Basis, units: float, label: String) -> void:
	var circles: Array = []
	for local in points:
		var p := project(orient, local)
		var r := units / p.z * focal(VIEW)
		if r * 2.0 < MIN_HIT_PX * 2.0:
			errors.append("%s are smaller than 72 px on screen" % label)
			return
		if not faces_camera(orient, local, normal):
			errors.append("%s do not face the player when their side is turned up" % label)
			return
		var c := Vector2(p.x, p.y)
		if not VIEW.grow(-r).has_point(c):
			errors.append("%s spill off the bench view" % label)
			return
		circles.append([c, r])
	for i in circles.size():
		for j in range(i + 1, circles.size()):
			if circles[i][0].distance_to(circles[j][0]) < circles[i][1] + circles[j][1]:
				errors.append("%s overlap, so one could hide another" % label)
				return
