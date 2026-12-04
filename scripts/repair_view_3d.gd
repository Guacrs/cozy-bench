extends "res://scripts/repair_view.gd"

## The 3D bench. The gadget is a real 3D object in the middle of the mat: drag
## anywhere on it to turn it over, and screws, the back cover and the board
## inside can only be touched once their side faces you. Everything else (tool
## rack, parts tray, screw dish, power button, instruction card, owner note,
## stars, coins and the polish step) is the same as the flat bench.

const Bench3D = preload("res://scripts/bench3d.gd")
const GadgetModel = preload("res://scripts/gadget_model.gd")
const VIEW := Bench3D.VIEW

var sub: SubViewport
var camera: Camera3D
var model: Node3D
var orient := Basis.IDENTITY
var spin_moved := 0.0
var world_env: WorldEnvironment
var key_light: DirectionalLight3D
var fill_light: DirectionalLight3D


func _ready() -> void:
	super._ready()
	sub = SubViewport.new()
	sub.size = Vector2i(VIEW.size * 2.0)
	sub.transparent_bg = true
	sub.own_world_3d = true
	sub.msaa_3d = Viewport.MSAA_2X
	sub.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(sub)
	camera = Camera3D.new()
	camera.fov = Bench3D.FOV
	camera.keep_aspect = Camera3D.KEEP_HEIGHT
	camera.position = Vector3(0, 0, Bench3D.CAM_DIST)
	camera.current = true
	sub.add_child(camera)
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color(1.0, 0.9, 0.78)
	env.ambient_light_energy = 0.55
	world_env = WorldEnvironment.new()
	world_env.environment = env
	sub.add_child(world_env)
	# Warm desk lamp from the upper left, and a soft cool fill from the right.
	key_light = DirectionalLight3D.new()
	key_light.light_color = Color(1.0, 0.86, 0.66)
	key_light.light_energy = 1.15
	key_light.rotation_degrees = Vector3(-38, -32, 0)
	sub.add_child(key_light)
	fill_light = DirectionalLight3D.new()
	fill_light.light_color = Color(0.85, 0.78, 0.62)
	fill_light.light_energy = 0.22
	fill_light.rotation_degrees = Vector3(-10, 140, 0)
	sub.add_child(fill_light)
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.8, 0.5)
	lamp.light_energy = 1.6
	lamp.omni_range = 9.0
	lamp.position = Vector3(-2.4, 2.6, 2.4)
	sub.add_child(lamp)
	model = GadgetModel.new()
	sub.add_child(model)
	visibility_changed.connect(func() -> void:
		sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS if visible else SubViewport.UPDATE_DISABLED
	)


func start(p_device: Dictionary, p_layout: Dictionary, p_steps: Array) -> void:
	orient = Bench3D.rest()
	model.build(p_device)
	model.basis = orient
	# Chrome in the toaster atlas goes dark if the room is dim. Raise the
	# ambient light instead of editing the painted textures.
	var env := world_env.environment
	if Bench3D.is_glb(p_device):
		BarleyArt.warm_up()
		env.ambient_light_color = Color(1.0, 0.96, 0.9)
		env.ambient_light_energy = 1.15
		key_light.light_energy = 0.72
		fill_light.light_energy = 0.55
	else:
		env.ambient_light_color = Color(1.0, 0.9, 0.78)
		env.ambient_light_energy = 0.55
		key_light.light_energy = 1.15
		fill_light.light_energy = 0.22
	super.start(p_device, p_layout, p_steps)
	sub.render_target_update_mode = SubViewport.UPDATE_ALWAYS


func _process(delta: float) -> void:
	super._process(delta)
	if not visible or session == null:
		return
	# Once it's back together, it settles front-up for the power-on.
	if (session.current_step() == "power_on" or session.powered) and gesture != "spin":
		orient = orient.slerp(Bench3D.rest(), 1.0 - exp(-delta * 5.0)).orthonormalized()
	model.basis = orient
	model.sync(session, twist, seated, dirt, readings, sticker_loose, delta, TWIST_NEEDED)


func _targets() -> Array:
	return Bench3D.targets(device, session, orient, seated)


# ---------------------------------------------------------------- input

func _press(point: Vector2) -> void:
	_end_gesture()
	gesture_start = point
	spin_moved = 0.0
	if _press_job(point):
		return
	for name in RACK:
		if Reach.rect(layout["tools"][name]).has_point(point):
			if not _tool_owned(name):
				_toast("The %s is waiting in the Workshop." % _shop_name(name))
				return
			_pick_tool(name)
			return
	var step: String = session.current_step()

	# Any piece that may go back now, not only the one the hint names, so a
	# valid order never soft-locks.
	if step == "close_shell":
		for cover in MatParts.returnable(session):
			if MatParts.rect_of(cover).has_point(point):
				var pid := str(cover.get("id", ""))
				_begin_drag("panel_%s" % pid, [{"id": "panel_%s" % pid, "rect": MatParts.rect_of(cover)}], point)
				return
	# Flat pieces off to the side: the screw dish, the parts tray and Power.
	if step == "rescrew":
		for raw in device.get("screws", []):
			var id := str(raw)
			if not session.screws_in.get(id, false) and not seated.has(id) and _screw_spot(id).has_point(point):
				_seat_screw_3d(id)
				return
	if step == "power_on" and Reach.rect(layout["power"]).has_point(point):
		gesture = "hold_power"
		hold_time = 0.0
		return
	if step == "swap_parts":
		var index := 0
		for part in device.get("parts", []):
			var pid := str(part.get("id", ""))
			var cell: Rect2 = Reach.rect(layout["tray"][RepairBoard.tray_key(index)])
			index += 1
			if session.broken_out.get(pid, false) and not session.installed.get(pid, false) and cell.has_point(point):
				_begin_drag("good_%s" % pid, [{"id": "good_%s" % pid, "rect": cell.grow(-18)}], point)
				session.hold_good(pid)
				return
	if step == "place_sticker" and not sticker_loose and not session.sticker_on:
		var well: Rect2 = Reach.rect(layout["tray"]["sticker"])
		if well.has_point(point):
			_begin_drag("sticker", [{"id": "sticker", "rect": Rect2(well.get_center() - Vector2(46, 46), Vector2(92, 92))}], point)
			session.hold_sticker()
			return
	if not VIEW.has_point(point):
		if _over_tray(point):
			_toast("New parts wait in the tray until the old ones are out.")
		return

	var list := _targets()
	if step == "place_sticker" and sticker_loose:
		var spot := Bench3D.find(list, "sticker_spot")
		if not spot.is_empty() and spot["visible"] and point.distance_to(spot["center"]) <= float(spot["radius"]) + 10.0:
			gesture = "press_badge"
			hold_time = 0.0
			return
	if step == "clean":
		for t in list:
			if t["visible"] and point.distance_to(t["center"]) <= float(t["radius"]) * 1.6:
				gesture = "scrub"
				_scrub(point, point)
				return
	var t := Bench3D.hit(list, point)
	var id := str(t.get("id", ""))
	if id.begins_with("screw_"):
		_begin_twist(id.trim_prefix("screw_"))
	elif id == "shell" or id.begins_with("lift_"):
		if step == "open_shell" and session.tool != "pry":
			_slip("That piece is clipped on. Pick up the pry tool first.")
			return
		gesture = "pry" if step == "open_shell" else "close"
		gesture_id = id.trim_prefix("lift_") if id.begins_with("lift_") else id
	elif id.begins_with("probe_"):
		_probe(id.trim_prefix("probe_"))
	elif id.begins_with("broken_"):
		gesture = "pull"
		gesture_id = id.trim_prefix("broken_")
	else:
		# Anywhere else on the bench turns the gadget.
		gesture = "spin"


func _move(from: Vector2, to: Vector2) -> void:
	match gesture:
		"spin":
			orient = Bench3D.spin(orient, to - from)
			spin_moved += from.distance_to(to)
		"press_badge":
			var spot := Bench3D.find(_targets(), "sticker_spot")
			if spot.is_empty() or to.distance_to(spot["center"]) > float(spot["radius"]) + 24.0:
				_end_gesture()
		"pull":
			if gesture_start.distance_to(to) >= PULL_DISTANCE:
				var pid := gesture_id
				var t := Bench3D.find(_targets(), "broken_%s" % pid)
				_end_gesture()
				if session.remove_broken(pid):
					_progress_made()
					var at: Vector2 = t.get("center", to)
					_fly("broken_%s" % pid, at, Reach.rect(layout["tray"]["discard"]).get_center())
					_juice(at, "pop")
		_:
			super._move(from, to)


func _release() -> void:
	if gesture == "spin":
		if spin_moved < 12.0:
			_missed(pointer)
		_end_gesture()
		_refresh_hint()
		queue_redraw()
		return
	if gesture == "drag":
		var id := gesture_id
		if id.begins_with("panel_"):
			var shell := Bench3D.find(_targets(), "shell")
			var near: bool = not shell.is_empty() and shell["visible"] and pointer.distance_to(shell["center"]) <= float(shell["radius"]) + 80.0
			if near and session.return_panel(id.trim_prefix("panel_")):
				_progress_made()
				_juice(shell["center"], "snap")
			elif shell.is_empty() or not shell["visible"]:
				_toast("Turn the back toward you, then drop the piece on it.")
				boost_until = _now() + 3.0
			else:
				_slip("Drop it back on the gadget.")
			_end_gesture()
			_refresh_hint()
			queue_redraw()
			return
		var list := _targets()
		var spot_id := "sticker_spot" if id == "sticker" else "slot_for_%s" % id.trim_prefix("good_")
		var spot := Bench3D.find(list, spot_id)
		var near: bool = not spot.is_empty() and spot["visible"] and pointer.distance_to(spot["center"]) <= float(spot["radius"]) + 60.0
		if spot.is_empty() or not spot["visible"]:
			_toast("Turn it so the open back faces you, then drop it in.")
			boost_until = _now() + 3.0
		elif id == "sticker":
			if near:
				sticker_loose = true
				_progress_made()
				audio.play("ui")
			else:
				_slip("The badge has one spot, marked with a pale ring.")
		else:
			var pid := id.trim_prefix("good_")
			if near and session.place_good(pid, session.part_slot(pid)):
				_progress_made()
				_juice(spot["center"], "snap")
			else:
				_slip("Almost. That part fits the socket the dead one came out of.")
		session.release_hold()
		_end_gesture()
		_refresh_hint()
		queue_redraw()
		return
	super._release()


## The shared twist (lefty-loosey, righty-tighty) needs to know where the
## screw is on screen; on this bench that follows the gadget as it turns.
func _twist_center(id: String) -> Vector2:
	var t := Bench3D.find(_targets(), "screw_%s" % id)
	return Vector2.INF if t.is_empty() else t["center"]


func _seat_screw_3d(id: String) -> void:
	seated[id] = true
	var t := Bench3D.find(_targets(), "screw_%s" % id)
	var to: Vector2 = t.get("center", VIEW.get_center())
	_fly("screw_%s" % id, _screw_park(id), to)
	audio.play("tick")
	_progress_made()
	if not t.is_empty() and not t["visible"]:
		_toast("It's back in its hole. Turn the gadget to reach it.")


func _scrub(from: Vector2, to: Vector2) -> void:
	var moved := maxf(from.distance_to(to), 6.0)
	for t in _targets():
		if not t["visible"] or not str(t["id"]).begins_with("grime_"):
			continue
		var id := str(t["id"]).trim_prefix("grime_")
		if to.distance_to(t["center"]) <= float(t["radius"]) + 12.0:
			dirt[id] = float(dirt.get(id, 1.0)) - moved * SCRUB_PER_PIXEL
			if float(dirt[id]) <= 0.0 and session.clean(id):
				dirt[id] = 0.0
				_progress_made()
				_juice(t["center"], "wipe")
			elif randf() < 0.25:
				audio.play("wipe")


func _probe(slot: String) -> void:
	if session.tool != "probe":
		_slip("Pick up the tester to check a part.")
		return
	var reading: String = session.probe(slot)
	if reading.is_empty():
		return
	readings[slot] = reading
	_progress_made()
	var p := Bench3D.project(orient, Bench3D.inside_point(device, slot))
	_juice(Vector2(p.x, p.y), "buzz" if reading == "dead" else "beep")


func _missed(_point: Vector2) -> void:
	var list := _targets()
	if list.is_empty():
		return
	for t in list:
		if t["visible"]:
			_toast("Not quite there. Touch the piece the card names.")
			return
	_toast(_turn_text(list[0]))
	boost_until = _now() + 3.0


func _turn_text(t: Dictionary) -> String:
	var id := str(t.get("id", ""))
	if id.begins_with("screw_"):
		return "Turn it over: drag the gadget to find the next screw."
	if id == "shell":
		return "Turn it over: drag the gadget so its back faces you."
	return "Turn it so the open back faces you."


func _instruction() -> Dictionary:
	var info: Dictionary = super._instruction()
	var step: String = session.current_step()
	if step == "unscrew":
		info["text"] = "Twist out every screw. Some hide on the back and edges.  (%d left)" % _count_false(session.screws_out)
	elif step == "rescrew":
		info["text"] = "Tap a screw in the dish, turn the gadget, then twist it home.  (%d left)" % _count_false(session.screws_in)
	elif step == "open_shell":
		info["text"] = "Pry the back cover off: pry tool, then drag on the back."
	var hint_id := str(session.hint().get("target", ""))
	var t := Bench3D.find(_targets(), hint_id)
	if not t.is_empty() and not t["visible"] and _now() >= toast_until:
		info["verb"] = "TURN"
		info["text"] = _turn_text(t)
	return info


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if session == null or layout.is_empty():
		return
	if BarleyArt.texture("bench_bg.png") != null:
		BarleyArt.draw_bench(self)
	else:
		_draw_room()
	draw_set_transform(shake_offset, 0.0, Vector2.ONE)
	if BarleyArt.texture("bench_bg.png") == null:
		_draw_mat()
	Paint.soft_shadow(self, _model_screen_rect().grow(-34), 40, Vector2(14, 22), 22, 0.28)
	if session.powered:
		Paint.glow(self, VIEW.get_center(), 360, Color(1.0, 0.86, 0.5, 0.3 * minf(1.0, (_now() - power_time) * 2.0)))
	draw_texture_rect(sub.get_texture(), VIEW, false)
	_draw_rack()
	_draw_organizer()
	_draw_dish_screws()
	_draw_tray_tokens()
	_draw_power()
	_draw_flyers()
	_draw_overlays()
	if _guide_on():
		_draw_guide()
	if gesture == "drag":
		var lifted := drag_rect
		Paint.soft_shadow(self, lifted.grow(-10), 14, Vector2(10, 22), 16, 0.5)
		if gesture_id == "sticker":
			_draw_badge(lifted.get_center(), 46, _drag_label())
		else:
			_draw_chip(lifted.grow(-12), _drag_label(), "new")
	elif gesture == "scrub":
		_draw_cloth(pointer)
	elif pressing and gesture in ["twist", "pry"]:
		_draw_tool(Rect2(pointer + Vector2(-50, -96), Vector2(100, 80)), session.tool, true)
	_draw_job()
	_draw_card()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	Paint.vignette(self, Rect2(Vector2.ZERO, size), 0.38)


## Where a screw waiting in the dish is drawn, as a 76 px touch spot.
func _screw_spot(id: String) -> Rect2:
	return Rect2(_screw_park(id) - Vector2(38, 38), Vector2(76, 76))


func _remove_origin() -> Vector2:
	var shell := Bench3D.find(_targets(), "shell")
	if not shell.is_empty():
		return shell["center"]
	return VIEW.get_center()


func _model_screen_rect() -> Rect2:
	var s := Bench3D.size_of(device) * 0.5
	var r := Rect2()
	var first := true
	for x in [-1, 1]:
		for y in [-1, 1]:
			for z in [-1, 1]:
				var p := Bench3D.project(orient, Vector3(x * s.x, y * s.y, z * s.z))
				if first:
					r = Rect2(Vector2(p.x, p.y), Vector2.ZERO)
					first = false
				else:
					r = r.expand(Vector2(p.x, p.y))
	return r


func _draw_dish_screws() -> void:
	if session.current_step() == "power_on" or session.powered:
		return
	for raw in device.get("screws", []):
		var id := str(raw)
		if session.screws_out.get(id, false) and not session.screws_in.get(id, false) and not seated.has(id) and not flyers.has("screw_%s" % id):
			Paint.screw(self, _screw_park(id), 19, float(id.hash() % 5), session.screw_head(id))


## Rings, readings and hold meters drawn over the 3D view, pinned to the parts.
func _draw_overlays() -> void:
	var list := _targets()
	if gesture == "twist":
		var t := Bench3D.find(list, "screw_%s" % gesture_id)
		if not t.is_empty():
			var k := clampf(absf(float(twist.get(gesture_id, 0.0))) / TWIST_NEEDED, 0.0, 1.0)
			draw_arc(t["center"], float(t["radius"]) + 4.0, -PI * 0.5, -PI * 0.5 + TAU * k, 40, AMBER, 5.0, true)
	if session.shell_open and not session.shell_closed:
		for slot in readings.keys():
			var part: Dictionary = session.part_in(slot)
			if bool(part.get("faulty", false)) and session.broken_out.get(str(part.get("id", "")), false):
				continue
			var local := Bench3D.inside_point(device, slot)
			if not Bench3D.faces_camera(orient, local, Vector3(0, 0, -1)):
				continue
			var p := Bench3D.project(orient, local)
			_draw_reading(Rect2(Vector2(p.x - 60, p.y - 30), Vector2(120, 60)), str(readings[slot]))
	if gesture == "press_badge":
		var spot := Bench3D.find(list, "sticker_spot")
		if not spot.is_empty():
			var squash := clampf(hold_time / HOLD_BADGE, 0.0, 1.0)
			draw_arc(spot["center"], float(spot["radius"]) + 10.0, -PI * 0.5, -PI * 0.5 + TAU * squash, 40, AMBER, 6.0, true)


func _draw_guide() -> void:
	var glow_col := Color(1.0, 0.85, 0.45, 1.0)
	var need: String = session.tool_for_step()
	if need != "hand" and session.tool != need:
		var tr: Rect2 = Reach.rect(layout["tools"][need])
		Paint.round_outline(self, tr.grow(6), 14, Color(glow_col, 0.5 + 0.45 * pulse), 5.0)
		_draw_ripples(tr.get_center(), 1.4)
		_draw_finger(tr.get_center() + Vector2(14, 18 + 6.0 * sin(anim_t * 6.0)))
		return
	var step: String = session.current_step()
	var target_id := str(session.hint().get("target", ""))
	var list := _targets()
	if target_id == "power":
		var pr: Rect2 = Reach.rect(layout["power"])
		var pc := pr.position + Vector2(64, pr.size.y * 0.5)
		_draw_ripples(pc, 1.4)
		_draw_finger(pc + Vector2(14, 18))
		return
	if step == "rescrew":
		var sid := target_id.trim_prefix("screw_")
		if not seated.has(sid):
			var dc: Vector2 = _screw_park(sid)
			_draw_ripples(dc, 1.2)
			_draw_finger(dc + Vector2(12, 16))
			return
	var t := Bench3D.find(list, target_id)
	var from := Vector2.INF
	if target_id.begins_with("good_") or (target_id == "sticker" and not sticker_loose):
		var index := 0
		for part in device.get("parts", []):
			if "good_%s" % str(part.get("id", "")) == target_id:
				from = Reach.rect(layout["tray"][RepairBoard.tray_key(index)]).get_center()
			index += 1
		if target_id == "sticker":
			from = Reach.rect(layout["tray"]["sticker"]).get_center()
		t = Bench3D.find(list, "sticker_spot" if target_id == "sticker" else "slot_for_%s" % target_id.trim_prefix("good_"))
	elif target_id == "sticker":
		t = Bench3D.find(list, "sticker_spot")
	if t.is_empty():
		return
	if not t["visible"]:
		_draw_turn_guide(t)
		return
	var c: Vector2 = t["center"]
	var r := float(t["radius"])
	if from != Vector2.INF:
		Paint.dashed_line(self, from, c, Color(glow_col, 0.85), 4.0, 12.0, 9.0, -anim_t * 40.0)
		Paint.arrow_head(self, c, c - from, 20, Color(glow_col, 0.95))
		var k := fposmod(anim_t / 1.6, 1.0)
		_draw_finger(from.lerp(c, k) + Vector2(14, 16))
		return
	draw_arc(c, r + 6.0, 0, TAU, 40, Color(glow_col, 0.35 + 0.45 * pulse), 4.0, true)
	if target_id.begins_with("screw_"):
		_draw_twist_guide(c)
	elif target_id == "shell":
		var k := fposmod(anim_t / 1.2, 1.0)
		var dir := Vector2(0, -1) if step == "open_shell" else Vector2(0, 1)
		Paint.dashed_line(self, c - dir * 40, c + dir * 60, Color(glow_col, 0.85), 4.0)
		Paint.arrow_head(self, c + dir * 70, dir, 20, Color(glow_col, 0.95))
		_draw_finger(c - dir * 40 + dir * 100 * k + Vector2(10, 10))
	elif target_id.begins_with("grime_"):
		var w := sin(anim_t * 5.0)
		_draw_cloth(c + Vector2(w * 28, absf(w) * 6))
	elif target_id.begins_with("broken_"):
		var to: Vector2 = Reach.rect(layout["tray"]["discard"]).get_center()
		var dir := (to - c).normalized()
		Paint.dashed_line(self, c, c + dir * 120, Color(glow_col, 0.85), 4.0, 12.0, 9.0, -anim_t * 40.0)
		Paint.arrow_head(self, c + dir * 130, dir, 20, Color(glow_col, 0.95))
		_draw_finger(c + dir * 60 * fposmod(anim_t / 1.2, 1.0) + Vector2(10, 10))
	else:
		_draw_ripples(c, 1.4)
		_draw_finger(c + Vector2(14, 18 + 6.0 * sin(anim_t * 6.0)))


## A hand sweeping across the gadget in the direction that brings the hidden
## piece around to face the player.
func _draw_turn_guide(t: Dictionary) -> void:
	var dir := turn_direction(orient, t["normal"], t["local"])
	var c := _model_screen_rect().get_center()
	var col := Color(1.0, 0.85, 0.45, 0.9)
	var a := c - dir * 110.0
	var b := c + dir * 110.0
	Paint.dashed_line(self, a, b, col, 5.0, 14.0, 10.0, -anim_t * 50.0)
	Paint.arrow_head(self, b + dir * 10.0, dir, 24, col)
	var k := fposmod(anim_t / 1.4, 1.0)
	_draw_finger(a.lerp(b, k) + Vector2(12, 14))


## Which way to drag so a face with this normal turns toward the camera.
static func turn_direction(o: Basis, normal: Vector3, local: Vector3 = Vector3.INF) -> Vector2:
	return Bench3D.turn_hint(o, normal, local)
