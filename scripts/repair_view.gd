extends Control

signal exited
signal next_requested

const Reach = preload("res://scripts/reach.gd")
const RepairSession = preload("res://scripts/repair_session.gd")
const RepairBoard = preload("res://scripts/repair_board.gd")
const DeviceArt = preload("res://scripts/device_art.gd")
const AudioFx = preload("res://scripts/audio_fx.gd")
const Paint = preload("res://scripts/paint.gd")

const INK := Color("3a2e26")
const CREAM := Color("f6ebd7")
const AMBER := Color("f2b950")
const MOSS := Color("6e8b74")
const MAT := Rect2(24, 96, 800, 600)
const ORGANIZER := Rect2(848, 96, 408, 600)
const CARD := Rect2(40, 584, 768, 102)
const STEP_LABELS := {
	"unscrew": "Unscrew",
	"open_shell": "Open",
	"clean": "Clean",
	"swap_parts": "Swap",
	"place_sticker": "Badge",
	"close_shell": "Close",
	"rescrew": "Screws",
	"power_on": "Power",
}

var device: Dictionary = {}
var layout: Dictionary = {}
var session = null
var audio: Node
var particles: CPUParticles2D
var confetti: CPUParticles2D
var hint_label: Label
var title_label: Label
var overlay: Control
var overlay_label: Label
var overlay_sub: Label
var next_button: Button
var intro: Control
var dragging := false
var drag_id := ""
var drag_rect := Rect2()
var grab_offset := Vector2.ZERO
var pointer := Vector2.ZERO
var shake_offset := Vector2.ZERO
var celebrating := false
var pulse := 0.0
var anim_t := 0.0
var toast_text := ""
var toast_until := 0.0
var boost_until := 0.0
var power_time := -1.0
var flyers := {}
var _celebrate_tween: Tween


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	audio = AudioFx.new()
	add_child(audio)
	particles = CPUParticles2D.new()
	particles.one_shot = true
	particles.emitting = false
	particles.amount = 16
	particles.lifetime = 0.5
	particles.explosiveness = 0.95
	particles.direction = Vector2(0, -1)
	particles.spread = 80
	particles.gravity = Vector2(0, 260)
	particles.initial_velocity_min = 60
	particles.initial_velocity_max = 150
	particles.scale_amount_min = 3
	particles.scale_amount_max = 6
	particles.z_index = 4
	add_child(particles)
	confetti = CPUParticles2D.new()
	confetti.one_shot = true
	confetti.emitting = false
	confetti.amount = 90
	confetti.lifetime = 1.8
	confetti.explosiveness = 0.92
	confetti.direction = Vector2(0, -1)
	confetti.spread = 70
	confetti.gravity = Vector2(0, 520)
	confetti.initial_velocity_min = 280
	confetti.initial_velocity_max = 560
	confetti.angular_velocity_min = -360
	confetti.angular_velocity_max = 360
	confetti.scale_amount_min = 5
	confetti.scale_amount_max = 9
	confetti.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	confetti.emission_rect_extents = Vector2(160, 20)
	var ramp := Gradient.new()
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
	ramp.colors = PackedColorArray([Color("f2b950"), Color("e07a5f"), Color("9cc5a1"), Color("a9b8e0"), Color("f6ebd7")])
	confetti.color_initial_ramp = ramp
	confetti.z_index = 5
	add_child(confetti)
	_build_chrome()
	_build_overlay()
	_build_intro()


func start(p_device: Dictionary, p_layout: Dictionary, p_steps: Array) -> void:
	if _celebrate_tween != null and _celebrate_tween.is_valid():
		_celebrate_tween.kill()
	device = p_device
	layout = p_layout
	session = RepairSession.new(p_device, p_steps)
	dragging = false
	drag_id = ""
	celebrating = false
	power_time = -1.0
	flyers.clear()
	toast_text = ""
	overlay.visible = false
	title_label.text = str(device.get("name", ""))
	visible = true
	var progress := get_node_or_null("/root/Progress")
	intro.visible = progress != null and not bool(progress.get("intro_seen"))
	_refresh_hint()
	queue_redraw()


func _process(delta: float) -> void:
	if not visible or session == null:
		return
	anim_t += delta
	pulse = 0.5 + 0.5 * sin(anim_t * 4.5)
	queue_redraw()


## Called for Android Back. The how-to card closes first; otherwise leave the bench.
func go_back() -> void:
	if intro.visible:
		_dismiss_intro()
		return
	audio.play("ui")
	exited.emit()


func _dismiss_intro() -> void:
	intro.visible = false
	var progress := get_node_or_null("/root/Progress")
	if progress != null:
		progress.intro_seen = true
		progress.save_data()
	boost_until = _now() + 3.0


func _now() -> float:
	return anim_t


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if session == null or celebrating or overlay.visible or intro.visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = event.position
		if event.pressed:
			_press(event.position)
		else:
			_release()
		accept_event()
	elif event is InputEventMouseMotion and dragging:
		pointer = event.position
		var top_left: Vector2 = event.position - grab_offset
		var playfield: Rect2 = Reach.rect(layout["playfield"])
		drag_rect.position = Reach.clamp_top_left(top_left, drag_rect.size, playfield)
		if drag_id.begins_with("grime_"):
			_wipe(event.position)
		queue_redraw()
		accept_event()


func _press(point: Vector2) -> void:
	var targets: Array = RepairBoard.targets_for(device, layout, session)
	var hit := Reach.hit_id(point, targets)
	if hit.is_empty():
		if _over_tray(point):
			_toast("Not yet. That part waits in the tray until its step.")
		elif MAT.has_point(point) or ORGANIZER.has_point(point):
			_toast("Not that one. Look for the glowing spot.")
		boost_until = _now() + 1.6
		return
	if hit.begins_with("good_") or hit == "sticker" or hit.begins_with("grime_"):
		for target in targets:
			if str(target["id"]) == hit:
				dragging = true
				drag_id = hit
				drag_rect = target["rect"]
				grab_offset = point - drag_rect.position
				break
		if hit.begins_with("good_"):
			session.hold_good(hit.trim_prefix("good_"))
			audio.play("ui")
		elif hit == "sticker":
			session.hold_sticker()
			audio.play("ui")
		elif hit.begins_with("grime_"):
			_wipe(point)
		return
	_activate(hit)


func _over_tray(point: Vector2) -> bool:
	for key in layout["tray"].keys():
		if Reach.rect(layout["tray"][key]).has_point(point):
			return true
	return false


func _release() -> void:
	if not dragging:
		return
	var drop := drag_rect.get_center()
	var id := drag_id
	dragging = false
	drag_id = ""
	if id.begins_with("good_"):
		var part_id := id.trim_prefix("good_")
		var slot_name: String = session.part_slot(part_id)
		if _near_slot(drop, slot_name) and session.place_good(part_id, slot_name):
			_juice(Reach.rect(layout["slots"][slot_name]).get_center(), "snap")
		else:
			_toast("Almost. Drop it on the glowing socket.")
			boost_until = _now() + 2.0
		session.release_hold()
	elif id == "sticker":
		var slot_name: String = session.sticker_slot()
		if _near_slot(drop, slot_name) and session.place_sticker(slot_name):
			_juice(Reach.rect(layout["slots"][slot_name]).get_center(), "snap")
		else:
			_toast("Almost. Drop the badge on the dashed spot.")
			boost_until = _now() + 2.0
		session.release_hold()
	_refresh_hint()
	queue_redraw()


func _wipe(point: Vector2) -> void:
	var targets: Array = RepairBoard.targets_for(device, layout, session)
	for target in targets:
		var target_id := str(target["id"])
		if target_id.begins_with("grime_") and (target["rect"] as Rect2).has_point(point):
			if session.clean(target_id.trim_prefix("grime_")):
				_juice((target["rect"] as Rect2).get_center(), "wipe")
				_refresh_hint()


func _activate(target_id: String) -> void:
	var before: String = session.current_step()
	var origin := _target_center(target_id)
	if not RepairBoard.apply(session, target_id):
		return
	if target_id == "power":
		_celebrate()
		return
	var kind := "snap"
	if before == "unscrew" or before == "rescrew":
		kind = "unscrew"
		var screw_id := target_id.trim_prefix("screw_")
		var home: Vector2 = Reach.rect(layout["screws"][screw_id]).get_center()
		var dish: Vector2 = Reach.rect(layout["screw_dish"][screw_id]).get_center()
		_fly(target_id, home if before == "unscrew" else dish, dish if before == "unscrew" else home)
	elif before == "clean":
		kind = "wipe"
	elif target_id.begins_with("broken_"):
		var discard: Vector2 = Reach.rect(layout["tray"]["discard"]).get_center()
		_fly(target_id, origin, discard)
	_juice(origin, kind)
	_refresh_hint()


func _fly(id: String, from: Vector2, to: Vector2) -> void:
	flyers[id] = {"from": from, "to": to, "start": _now(), "dur": 0.38}


func _flying(id: String) -> Dictionary:
	if not flyers.has(id):
		return {}
	var f: Dictionary = flyers[id]
	if _now() - float(f["start"]) > float(f["dur"]):
		flyers.erase(id)
		return {}
	return f


func _near_slot(point: Vector2, slot_name: String) -> bool:
	if slot_name.is_empty() or not layout["slots"].has(slot_name):
		return false
	return Reach.snaps(
		point,
		Reach.rect(layout["slots"][slot_name]),
		float(layout["snap_distance"]),
		float(layout["snap_slop"])
	)


func _target_center(target_id: String) -> Vector2:
	for target in RepairBoard.targets_for(device, layout, session):
		if str(target["id"]) == target_id:
			return (target["rect"] as Rect2).get_center()
	return size * 0.5


func _juice(at: Vector2, kind: String) -> void:
	audio.play(kind)
	particles.position = at
	particles.color = Color("ffe1a8") if kind != "wipe" else Color("e8dcc6")
	particles.restart()
	var progress := get_node_or_null("/root/Progress")
	if progress == null or not progress.shake:
		return
	var tw := create_tween()
	tw.tween_method(_set_shake, Vector2.ZERO, Vector2(3, 0), 0.04)
	tw.tween_method(_set_shake, Vector2(3, 0), Vector2(-2, 1), 0.05)
	tw.tween_method(_set_shake, Vector2(-2, 1), Vector2.ZERO, 0.05)


func _set_shake(value: Vector2) -> void:
	shake_offset = value
	queue_redraw()


func _celebrate() -> void:
	celebrating = true
	power_time = _now()
	var progress := get_node_or_null("/root/Progress")
	if progress != null:
		progress.mark_complete(str(device.get("id", "")))
	var body: Rect2 = Reach.rect(layout["device_body"])
	audio.play("power")
	confetti.position = body.get_center() + Vector2(0, -40)
	confetti.restart()
	overlay_label.text = "%s works again!" % str(device.get("name", "It"))
	overlay_sub.text = _repaired_count_text()
	next_button.visible = _has_unrepaired_other()
	_celebrate_tween = create_tween()
	_celebrate_tween.tween_interval(1.4)
	_celebrate_tween.tween_callback(func() -> void:
		if visible and celebrating:
			overlay.visible = true
	)


func _repaired_count_text() -> String:
	var catalog := get_node_or_null("/root/Catalog")
	var progress := get_node_or_null("/root/Progress")
	if catalog == null or progress == null:
		return ""
	var total: int = catalog.devices.size()
	var done := 0
	for d in catalog.devices:
		if progress.is_complete(str(d.get("id", ""))):
			done += 1
	if done >= total:
		return "Every gadget on the bench is fixed. Lovely work."
	return "%d of %d gadgets fixed." % [done, total]


func _has_unrepaired_other() -> bool:
	var catalog := get_node_or_null("/root/Catalog")
	var progress := get_node_or_null("/root/Progress")
	if catalog == null or progress == null:
		return false
	for d in catalog.devices:
		var id := str(d.get("id", ""))
		if id != str(device.get("id", "")) and not progress.is_complete(id):
			return true
	return false


# ---------------------------------------------------------------- guidance text

func _toast(text: String) -> void:
	toast_text = text
	toast_until = _now() + 2.6


func _refresh_hint() -> void:
	if session == null:
		return
	var steps := _visible_steps()
	var step: String = session.current_step()
	var index := steps.find(step)
	if step == "done" or index < 0:
		hint_label.text = "Repaired"
	else:
		hint_label.text = "Step %d of %d" % [index + 1, steps.size()]


func _visible_steps() -> Array:
	var out: Array = []
	for step in session.steps:
		if str(step) == "place_sticker" and not session.has_sticker():
			continue
		out.append(str(step))
	return out


## The verb and sentence shown on the instruction card.
func _instruction() -> Dictionary:
	var step: String = session.current_step()
	match step:
		"unscrew":
			var left := 0
			for v in session.screws_out.values():
				if not v:
					left += 1
			return {"verb": "TAP", "text": "Tap each glowing screw to take it out.  (%d left)" % left}
		"open_shell":
			return {"verb": "TAP", "text": "Tap the case to lift the lid off."}
		"clean":
			var dusty := 0
			for v in session.grime_done.values():
				if not v:
					dusty += 1
			return {"verb": "RUB", "text": "Rub the dust off the board.  (%d spots left)" % dusty}
		"swap_parts":
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				if not session.broken_out.get(part_id, false):
					return {"verb": "TAP", "text": "Tap the cracked %s to pull it out." % str(part.get("name", "part"))}
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				if not session.installed.get(part_id, false):
					return {"verb": "DRAG", "text": "Drag the new %s from the tray into its socket." % str(part.get("name", "part"))}
		"place_sticker":
			return {"verb": "DRAG", "text": "Drag the %s onto the dashed spot." % str(device["sticker"].get("name", "badge"))}
		"close_shell":
			return {"verb": "TAP", "text": "All fixed inside. Tap the case to close the lid."}
		"rescrew":
			return {"verb": "TAP", "text": "Tap the screws in the dish to put them back."}
		"power_on":
			return {"verb": "PRESS", "text": "Press the big Power button!"}
	return {"verb": "DONE", "text": "%s works again." % str(device.get("name", "It"))}


func _on_hint_pressed() -> void:
	audio.play("ui")
	boost_until = _now() + 3.0
	_toast(str(_instruction()["text"]))
	queue_redraw()


func _on_reset_pressed() -> void:
	if session == null:
		return
	dragging = false
	drag_id = ""
	var result: String = session.reset_parts()
	audio.play("ui")
	if result == "sealed":
		_toast("The lid is closed, so the new parts stay put.")
	elif result == "returned":
		_toast("New parts are back in the tray.")
	else:
		_toast("Nothing to put back yet.")
	_refresh_hint()
	queue_redraw()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if session == null or layout.is_empty():
		return
	_draw_room()
	draw_set_transform(shake_offset, 0.0, Vector2.ONE)
	_draw_mat()
	_draw_organizer()
	var body: Rect2 = Reach.rect(layout["device_body"])
	var opened: bool = session.shell_open and not session.shell_closed
	if session.powered:
		Paint.glow(self, body.get_center(), 420, Color(1.0, 0.86, 0.5, 0.35 * minf(1.0, (_now() - power_time) * 2.0)))
	DeviceArt.draw(self, device, body, opened, session.powered, anim_t)
	if opened:
		_draw_interior()
	_draw_screws()
	_draw_tray_tokens()
	_draw_power()
	_draw_flyers()
	_draw_guide()
	if dragging and (drag_id.begins_with("good_") or drag_id == "sticker"):
		var lifted := drag_rect
		Paint.soft_shadow(self, lifted.grow(-10), 14, Vector2(10, 22), 16, 0.5)
		if drag_id == "sticker":
			_draw_badge(lifted.get_center(), 46, _drag_label())
		else:
			_draw_chip(lifted.grow(-12), _drag_label(), "new")
	elif dragging and drag_id.begins_with("grime_"):
		_draw_cloth(pointer)
	_draw_card()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_room() -> void:
	# Warm wooden desk under everything.
	Paint.round_rect(self, Rect2(Vector2.ZERO, size), 0, Color("8a5a36"), Color("6a4128"))
	for i in 9:
		var y := 92.0 + i * 78.0
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.25, 0.14, 0.07, 0.35), 2.0)
		for k in 6:
			var x := Paint.hash01(i * 17 + k * 5) * size.x
			var w := 60.0 + Paint.hash01(i * 3 + k) * 140.0
			draw_line(Vector2(x, y + 20 + k * 9), Vector2(x + w, y + 22 + k * 9), Color(1, 0.85, 0.6, 0.06), 2.0)
	# Wall strip behind the top bar.
	Paint.round_rect(self, Rect2(0, 0, size.x, 90), 0, Color("2b211b"), Color("3b2d23"))
	draw_rect(Rect2(0, 88, size.x, 4), Color(0, 0, 0, 0.25))
	# Desk lamp light pooling over the work area.
	Paint.glow(self, Vector2(430, 330), 560, Color(1.0, 0.82, 0.5, 0.28), 12)


func _draw_mat() -> void:
	Paint.soft_shadow(self, MAT, 18, Vector2(0, 8), 12, 0.35)
	Paint.round_rect(self, MAT, 18, Color("467563"), Color("355c4d"))
	var inner := MAT.grow(-14)
	var step := 40.0
	var x := inner.position.x
	var col := 0
	while x <= inner.end.x:
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(1, 1, 1, 0.16 if col % 5 == 0 else 0.07), 1.5 if col % 5 == 0 else 1.0)
		x += step
		col += 1
	var y := inner.position.y
	var row := 0
	while y <= inner.end.y:
		draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), Color(1, 1, 1, 0.16 if row % 5 == 0 else 0.07), 1.5 if row % 5 == 0 else 1.0)
		y += step
		row += 1
	Paint.round_outline(self, MAT, 18, Color("2a4a3e"), 3.0)
	Paint.round_outline(self, MAT.grow(-6), 14, Color(1, 1, 1, 0.12), 1.5)


func _draw_organizer() -> void:
	Paint.soft_shadow(self, ORGANIZER, 18, Vector2(0, 8), 12, 0.35)
	Paint.round_rect(self, ORGANIZER, 18, Color("e2bd87"), Color("c99d65"))
	Paint.round_outline(self, ORGANIZER, 18, Color("8c5a32"), 3.0)
	Paint.text_left(self, Vector2(874, 134), "Parts tray", 24, INK, -1, true)
	for key in ["part0", "part1", "sticker"]:
		_well(Reach.rect(layout["tray"][key]), Color("b98b56"))
	var discard: Rect2 = Reach.rect(layout["tray"]["discard"])
	_well(discard, Color("8e6a48"))
	Paint.text_center(self, Rect2(discard.position + Vector2(0, discard.size.y - 30), Vector2(discard.size.x, 24)), "Broken bin", 16, Color("f3e2c4"), true)
	var showing_power: bool = session.current_step() == "power_on" or session.powered
	if not showing_power:
		var dish := Rect2(866, 520, 380, 100)
		Paint.text_left(self, Vector2(874, 512), "Screw dish", 16, Color("6b4a2c"), -1, true)
		Paint.soft_shadow(self, dish, 50, Vector2(0, 5), 8, 0.3)
		Paint.round_rect(self, dish, 50, Color("d8d3cc"), Color("9e978f"))
		Paint.round_rect(self, dish.grow(-10), 40, Color("8e8780"), Color("b9b2aa"))
		Paint.round_outline(self, dish, 50, Color("6d6660"), 2.0)


func _well(r: Rect2, color: Color) -> void:
	Paint.round_rect(self, r, 16, color.darkened(0.18), color)
	draw_rect(Rect2(r.position + Vector2(10, 2), Vector2(r.size.x - 20, 6)), Color(0, 0, 0, 0.14))
	Paint.round_outline(self, r, 16, color.darkened(0.4), 2.0)


func _draw_interior() -> void:
	for part in device.get("parts", []):
		var part_id := str(part.get("id", ""))
		var slot: Rect2 = Reach.rect(layout["slots"][str(part.get("slot", ""))])
		_draw_socket(slot)
		var part_name := str(part.get("name", ""))
		if session.installed.get(part_id, false):
			_draw_chip(slot.grow(-12), part_name, "new")
		elif not session.broken_out.get(part_id, false):
			if not flyers.has("broken_%s" % part_id):
				_draw_chip(slot.grow(-12), part_name, "broken")
		else:
			Paint.text_center(self, slot, part_name, 15, Color(1, 1, 1, 0.45))
	if session.has_sticker():
		var spot: Rect2 = Reach.rect(layout["slots"]["slot_sticker"])
		if session.sticker_on:
			_draw_badge(spot.get_center(), 40, str(device["sticker"].get("name", "")))
		else:
			Paint.dashed_round_rect(self, spot.grow(-8), 16, Color(1, 1, 1, 0.35), 2.5)
			_draw_star(spot.get_center(), 22, Color(1, 1, 1, 0.18))
	for grime_id in device.get("grime", []):
		var key := str(grime_id)
		if session.grime_done.get(key, false):
			continue
		_draw_dust(Reach.rect(layout["grime"][key]), key.hash())


func _draw_socket(slot: Rect2) -> void:
	Paint.round_rect(self, slot.grow(-2), 12, Color("1b2f28"), Color("24413a"))
	Paint.round_outline(self, slot.grow(-2), 12, Color("0f1c18"), 2.0)
	for i in 7:
		var x := slot.position.x + 22 + i * (slot.size.x - 44) / 6.0
		draw_rect(Rect2(x - 3, slot.position.y + 4, 6, 6), Color("c9a25b"))
		draw_rect(Rect2(x - 3, slot.end.y - 10, 6, 6), Color("c9a25b"))


func _draw_chip(r: Rect2, label: String, state: String) -> void:
	var base := Color("f2cc8f")
	if state == "broken":
		base = Color("6f5048")
	elif state == "waiting":
		base = Color("e8d3ad")
	# Gold pins on both long sides.
	for i in 6:
		var x := r.position.x + 16 + i * (r.size.x - 32) / 5.0
		draw_rect(Rect2(x - 4, r.position.y - 6, 8, 8), Color("d7b46a") if state != "broken" else Color("7d6a4a"))
		draw_rect(Rect2(x - 4, r.end.y - 2, 8, 8), Color("d7b46a") if state != "broken" else Color("7d6a4a"))
	Paint.round_rect(self, r, 10, base.lightened(0.1), base.darkened(0.12))
	Paint.round_outline(self, r, 10, base.darkened(0.45), 2.0)
	var text_color := INK
	if state == "broken":
		text_color = Color("f1d9c9")
		# Crack, scorch and a curl of smoke.
		var a := r.position + Vector2(r.size.x * 0.18, r.size.y * 0.2)
		var crack := PackedVector2Array([a, a + Vector2(24, 18), a + Vector2(14, 34), a + Vector2(44, 52), a + Vector2(38, 66)])
		draw_polyline(crack, Color("2b1a16"), 3.0, true)
		draw_circle(r.position + Vector2(r.size.x * 0.72, r.size.y * 0.35), 16, Color(0.1, 0.06, 0.05, 0.45))
		for k in 3:
			var phase := fposmod(anim_t * 0.6 + k * 0.33, 1.0)
			var p := r.position + Vector2(r.size.x * 0.72 + sin(phase * 6.0 + k) * 8.0, r.size.y * 0.3 - phase * 46.0)
			draw_circle(p, 6.0 + phase * 8.0, Color(0.85, 0.82, 0.78, 0.35 * (1.0 - phase)))
	elif state == "new":
		draw_line(r.position + Vector2(14, 8), Vector2(r.end.x - 30, r.position.y + 8), Color(1, 1, 1, 0.45), 3.0)
	if state == "waiting":
		text_color = Color(INK, 0.55)
	Paint.text_center(self, Rect2(r.position + Vector2(4, r.size.y * 0.5 - 2), Vector2(r.size.x - 8, r.size.y * 0.5)), label, 16, text_color, true)
	var icon_c := r.position + Vector2(r.size.x * 0.5, r.size.y * 0.32)
	draw_rect(Rect2(icon_c - Vector2(16, 9), Vector2(32, 18)), base.darkened(0.3 if state != "broken" else 0.1))


func _draw_badge(c: Vector2, radius: float, label: String) -> void:
	Paint.soft_shadow(self, Rect2(c - Vector2(radius, radius), Vector2(radius, radius) * 2.0), radius, Vector2(0, 4), 6, 0.3)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-20, radius * 0.6), c + Vector2(-34, radius + 22), c + Vector2(-14, radius + 14), c + Vector2(-4, radius + 26)]), Color("c0563f"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(20, radius * 0.6), c + Vector2(34, radius + 22), c + Vector2(14, radius + 14), c + Vector2(4, radius + 26)]), Color("c0563f"))
	draw_circle(c, radius, Color("e6a23c"))
	draw_circle(c, radius * 0.82, Color("f8d77c"))
	_draw_star(c, radius * 0.55, Color("e07a5f"))
	if not label.is_empty():
		Paint.text_center(self, Rect2(c + Vector2(-90, radius + 26), Vector2(180, 22)), label, 15, INK, true)


func _draw_star(c: Vector2, radius: float, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 10:
		var a := -PI * 0.5 + i * PI / 5.0
		var rr := radius if i % 2 == 0 else radius * 0.45
		pts.append(c + Vector2(cos(a), sin(a)) * rr)
	draw_colored_polygon(pts, color)


func _draw_dust(r: Rect2, seed_value: int) -> void:
	var c := r.get_center()
	for i in 9:
		var ang := Paint.hash01(seed_value + i * 11) * TAU
		var dist := Paint.hash01(seed_value + i * 23) * r.size.x * 0.28
		var rad := 14.0 + Paint.hash01(seed_value + i * 37) * 16.0
		draw_circle(c + Vector2(cos(ang), sin(ang)) * dist, rad, Color(0.6, 0.5, 0.38, 0.72))
	for i in 14:
		var ang := Paint.hash01(seed_value + i * 53) * TAU
		var dist := Paint.hash01(seed_value + i * 71) * r.size.x * 0.45
		draw_circle(c + Vector2(cos(ang), sin(ang)) * dist, 2.5, Color(0.35, 0.3, 0.24, 0.7))
	# Fluffy curl.
	draw_arc(c + Vector2(6, -4), 12, 0.4, PI * 1.6, 12, Color(0.85, 0.8, 0.7, 0.5), 2.0, true)


func _draw_cloth(at: Vector2) -> void:
	var r := Rect2(at - Vector2(34, 26), Vector2(68, 52))
	Paint.soft_shadow(self, r, 14, Vector2(4, 8), 6, 0.3)
	Paint.round_rect(self, r, 14, Color("9cc5d9"), Color("7aa7bf"))
	for i in 3:
		draw_line(r.position + Vector2(10, 14 + i * 12), r.position + Vector2(58, 12 + i * 12), Color(1, 1, 1, 0.3), 2.0)


func _draw_screws() -> void:
	for screw_id in device.get("screws", []):
		var key := str(screw_id)
		var home: Vector2 = Reach.rect(layout["screws"][key]).get_center()
		var dish: Vector2 = Reach.rect(layout["screw_dish"][key]).get_center()
		var flying := flyers.has("screw_%s" % key)
		if not session.screws_out.get(key, false):
			Paint.screw(self, home, 21, float(key.hash() % 7))
		elif not session.screws_in.get(key, false):
			Paint.screw_hole(self, home, 12)
			if not flying:
				Paint.screw(self, dish, 20, float(key.hash() % 5))
		elif not flying:
			Paint.screw(self, home, 21, 0.3)


func _draw_tray_tokens() -> void:
	var index := 0
	var discard: Rect2 = Reach.rect(layout["tray"]["discard"])
	var stacked := 0
	for part in device.get("parts", []):
		var part_id := str(part.get("id", ""))
		var tray_key := "part0" if index == 0 else "part1"
		var home: Rect2 = Reach.rect(layout["tray"][tray_key])
		index += 1
		var part_name := str(part.get("name", ""))
		if not session.installed.get(part_id, false):
			if dragging and drag_id == "good_%s" % part_id:
				Paint.dashed_round_rect(self, home.grow(-10), 12, Color(INK, 0.35), 2.0)
			else:
				var ready: bool = session.broken_out.get(part_id, false)
				_draw_chip(home.grow(-18), part_name, "new" if ready else "waiting")
		if session.broken_out.get(part_id, false) and not flyers.has("broken_%s" % part_id):
			var chip := Rect2(discard.position + Vector2(18, 16 + stacked * 34), Vector2(discard.size.x - 36, 28))
			Paint.round_rect(self, chip, 6, Color("6f5048"), Color("5a3d36"))
			draw_line(chip.position + Vector2(20, 6), chip.position + Vector2(34, 22), Color("2b1a16"), 2.0)
			stacked += 1
	if session.has_sticker() and not session.sticker_on and not (dragging and drag_id == "sticker"):
		var well: Rect2 = Reach.rect(layout["tray"]["sticker"])
		_draw_badge(well.get_center() + Vector2(0, -16), 34, str(device["sticker"].get("name", "")))


func _draw_power() -> void:
	if not (str(session.current_step()) == "power_on" or session.powered):
		return
	var power: Rect2 = Reach.rect(layout["power"])
	var live: bool = session.current_step() == "power_on"
	if live:
		Paint.glow(self, power.get_center(), 170, Color(0.6, 1.0, 0.6, 0.35 + 0.3 * pulse))
	var press := 0.0 if live else 6.0
	var face := Rect2(power.position + Vector2(0, press), power.size - Vector2(0, 6))
	Paint.round_rect(self, Rect2(power.position + Vector2(0, 8), power.size - Vector2(0, 6)), 60, Color("3f5a45"), Color("2f4434"))
	Paint.round_rect(self, face, 60, Color("8fbf8f"), Color("5e8f66"))
	Paint.round_outline(self, face, 60, Color("2f4434"), 2.5)
	var ic := face.position + Vector2(64, face.size.y * 0.5)
	draw_arc(ic, 22, -PI * 0.5 + 0.7, PI * 1.5 - 0.7, 24, CREAM, 6.0, true)
	draw_line(ic + Vector2(0, -30), ic + Vector2(0, -4), CREAM, 6.0, true)
	Paint.text_center(self, Rect2(face.position + Vector2(96, 0), Vector2(face.size.x - 110, face.size.y)), "POWER", 30, CREAM, true)


func _draw_flyers() -> void:
	for id in flyers.keys().duplicate():
		var f := _flying(str(id))
		if f.is_empty():
			continue
		var k := clampf((_now() - float(f["start"])) / float(f["dur"]), 0.0, 1.0)
		var e := 1.0 - pow(1.0 - k, 3.0)
		var from: Vector2 = f["from"]
		var to: Vector2 = f["to"]
		var p := from.lerp(to, e) + Vector2(0, -sin(k * PI) * 90.0)
		if str(id).begins_with("screw_"):
			Paint.screw(self, p, 20, k * 8.0)
		else:
			_draw_chip(Rect2(p - Vector2(60, 36), Vector2(120, 72)), "", "broken")


## Shows the player exactly where to touch: ripples for taps, an animated path for drags.
func _draw_guide() -> void:
	if session.is_complete() or celebrating:
		return
	var target_id := str(session.hint().get("target", ""))
	var rect := Rect2()
	var found := false
	for target in RepairBoard.targets_for(device, layout, session):
		if str(target["id"]) == target_id:
			rect = target["rect"]
			found = true
			break
	if not found:
		return
	var boosted := _now() < boost_until
	var glow_col := Color(1.0, 0.85, 0.45, 1.0)
	var is_drag := target_id.begins_with("good_") or target_id == "sticker"
	var outline_rect := rect.grow(4)
	if target_id == "power":
		outline_rect = rect.grow(8)
	if not (dragging and is_drag):
		Paint.round_outline(self, outline_rect, 18, Color(glow_col, 0.45 + 0.45 * pulse), 4.0 + (3.0 if boosted else 0.0))
	if is_drag:
		var dest := _drag_destination(target_id)
		if dest.size == Vector2.ZERO:
			return
		Paint.dashed_round_rect(self, dest.grow(-4), 14, Color(glow_col, 0.6 + 0.4 * pulse), 4.0, -anim_t * 40.0)
		if dragging:
			return
		var a := rect.get_center()
		var b := dest.get_center()
		var mid := (a + b) * 0.5 + Vector2(0, -120)
		var pts := PackedVector2Array()
		for i in 25:
			var s := float(i) / 24.0
			pts.append(a.lerp(mid, s).lerp(mid.lerp(b, s), s))
		for i in 24:
			if i % 2 == 0:
				draw_line(pts[i], pts[i + 1], Color(glow_col, 0.8), 4.0, true)
		Paint.arrow_head(self, b, b - pts[22], 22, Color(glow_col, 0.95))
		var k := fposmod(anim_t / (1.1 if boosted else 1.6), 1.0)
		var gi := int(k * 24.0)
		var ghost_c: Vector2 = pts[clampi(gi, 0, 24)]
		var ghost := Rect2(ghost_c - Vector2(46, 30), Vector2(92, 60))
		Paint.round_rect(self, ghost, 12, Color(1, 0.95, 0.8, 0.55 * (1.0 - k * 0.6)))
		_draw_finger(ghost_c + Vector2(18, 20))
	else:
		var c := rect.get_center()
		if target_id == "power":
			c = rect.position + Vector2(64, rect.size.y * 0.5)
		var period := 1.0 if boosted else 1.4
		for i in 2:
			var k := fposmod(anim_t / period + i * 0.5, 1.0)
			draw_arc(c, 18.0 + k * (60.0 if boosted else 44.0), 0, TAU, 40, Color(glow_col, (1.0 - k) * 0.9), 4.0, true)
		_draw_finger(c + Vector2(14, 18 + 6.0 * sin(anim_t * 6.0)))


func _drag_destination(target_id: String) -> Rect2:
	if target_id == "sticker":
		return Reach.rect(layout["slots"][session.sticker_slot()])
	var slot_name: String = session.part_slot(target_id.trim_prefix("good_"))
	if slot_name.is_empty() or not layout["slots"].has(slot_name):
		return Rect2()
	return Reach.rect(layout["slots"][slot_name])


## A simple pointing fingertip drawn from circles, so no image files are needed.
func _draw_finger(tip: Vector2) -> void:
	var skin := Color("f4d6b8")
	var line := Color("8c5a32")
	var r := Rect2(tip + Vector2(-12, 0), Vector2(24, 54))
	Paint.soft_shadow(self, r, 12, Vector2(4, 6), 5, 0.25)
	Paint.round_rect(self, r, 12, skin, skin.darkened(0.08))
	Paint.round_outline(self, r, 12, line, 2.0)
	var palm := Rect2(tip + Vector2(-16, 34), Vector2(44, 40))
	Paint.round_rect(self, palm, 14, skin, skin.darkened(0.1))
	Paint.round_outline(self, palm, 14, line, 2.0)
	draw_rect(Rect2(tip + Vector2(-10, 30), Vector2(20, 10)), skin)
	draw_arc(tip + Vector2(0, 12), 6, PI * 1.1, PI * 1.9, 8, Color(line, 0.6), 1.5, true)


func _draw_card() -> void:
	var info := _instruction()
	Paint.panel(self, CARD, 18, CREAM, 1.0)
	var verb := str(info["verb"])
	var verb_colors := {"TAP": Color("e07a5f"), "DRAG": Color("5b8fb0"), "RUB": Color("9a7b4f"), "PRESS": MOSS, "DONE": MOSS}
	var vc: Color = verb_colors.get(verb, MOSS)
	var pill := Rect2(CARD.position + Vector2(16, 12), Vector2(96, 36))
	Paint.round_rect(self, pill, 18, vc.lightened(0.1), vc.darkened(0.1))
	Paint.text_center(self, pill, verb, 18, CREAM, true)
	var text := str(info["text"])
	var color := INK
	if _now() < toast_until and not toast_text.is_empty():
		text = toast_text
		color = Color("a0452f")
	Paint.text_left(self, CARD.position + Vector2(128, 38), text, 21, color, CARD.size.x - 140, true)
	# Step tracker.
	var steps := _visible_steps()
	var current: String = session.current_step()
	var cur_index := steps.find(current)
	if current == "done":
		cur_index = steps.size()
	var row := Rect2(CARD.position + Vector2(16, 58), Vector2(CARD.size.x - 32, 30))
	var gap := 6.0
	var w := (row.size.x - gap * (steps.size() - 1)) / float(steps.size())
	for i in steps.size():
		var chip := Rect2(row.position + Vector2(i * (w + gap), 0), Vector2(w, row.size.y))
		var label := str(STEP_LABELS.get(steps[i], steps[i]))
		if i < cur_index:
			Paint.round_rect(self, chip, 15, MOSS.lightened(0.1), MOSS)
			draw_polyline(PackedVector2Array([chip.position + Vector2(9, 15), chip.position + Vector2(13, 20), chip.position + Vector2(20, 10)]), CREAM, 2.5, true)
			Paint.text_center(self, Rect2(chip.position + Vector2(18, 0), chip.size - Vector2(20, 0)), label, 13, CREAM, true)
		elif i == cur_index:
			Paint.round_rect(self, chip.grow(2.0 * pulse), 16, AMBER.lightened(0.15), AMBER)
			Paint.round_outline(self, chip.grow(2.0 * pulse), 16, Color("a0452f"), 2.0)
			Paint.text_center(self, chip, label, 15, INK, true)
		else:
			Paint.round_outline(self, chip, 15, Color(INK, 0.3), 2.0)
			Paint.text_center(self, chip, label, 14, Color(INK, 0.5))


func _drag_label() -> String:
	if drag_id == "sticker" and session.has_sticker():
		return str(device["sticker"].get("name", ""))
	if drag_id.begins_with("good_"):
		var part_id := drag_id.trim_prefix("good_")
		for part in device.get("parts", []):
			if str(part.get("id", "")) == part_id:
				return str(part.get("name", ""))
	return ""


# ---------------------------------------------------------------- chrome and overlays

func _build_chrome() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	bar.offset_left = 16
	bar.offset_top = 12
	bar.offset_right = -16
	bar.offset_bottom = 76
	bar.add_theme_constant_override("separation", 12)
	bar.mouse_filter = MOUSE_FILTER_STOP
	add_child(bar)

	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(110, 56)
	back.pressed.connect(func() -> void:
		audio.play("ui")
		exited.emit()
	)
	bar.add_child(back)

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.mouse_filter = MOUSE_FILTER_IGNORE
	titles.add_theme_constant_override("separation", 0)
	bar.add_child(titles)
	title_label = Label.new()
	title_label.text = "Cozy Bench"
	title_label.add_theme_font_override("font", Paint.bold())
	title_label.add_theme_font_size_override("font_size", 28)
	title_label.add_theme_color_override("font_color", CREAM)
	titles.add_child(title_label)
	hint_label = Label.new()
	hint_label.text = ""
	hint_label.add_theme_font_size_override("font_size", 17)
	hint_label.add_theme_color_override("font_color", Color("ffd08a"))
	titles.add_child(hint_label)

	var hint := Button.new()
	hint.text = "Hint"
	hint.custom_minimum_size = Vector2(120, 56)
	hint.pressed.connect(_on_hint_pressed)
	bar.add_child(hint)

	var reset := Button.new()
	reset.text = "Reset parts"
	reset.custom_minimum_size = Vector2(170, 56)
	reset.pressed.connect(_on_reset_pressed)
	bar.add_child(reset)


func _card_shell() -> Array:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	root.visible = false
	root.mouse_filter = MOUSE_FILTER_STOP
	add_child(root)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.color = Color(0.12, 0.08, 0.05, 0.55)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.mouse_filter = MOUSE_FILTER_IGNORE
	root.add_child(center)
	var card := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CREAM
	style.set_corner_radius_all(26)
	style.set_border_width_all(3)
	style.border_color = Color("c99d65")
	style.shadow_color = Color(0, 0, 0, 0.35)
	style.shadow_size = 18
	style.shadow_offset = Vector2(0, 8)
	style.content_margin_left = 40
	style.content_margin_right = 40
	style.content_margin_top = 30
	style.content_margin_bottom = 30
	card.add_theme_stylebox_override("panel", style)
	center.add_child(card)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 14)
	card.add_child(box)
	return [root, box]


func _build_overlay() -> void:
	var parts := _card_shell()
	overlay = parts[0]
	var box: VBoxContainer = parts[1]
	overlay_label = Label.new()
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.add_theme_font_override("font", Paint.bold())
	overlay_label.add_theme_font_size_override("font_size", 36)
	overlay_label.add_theme_color_override("font_color", INK)
	box.add_child(overlay_label)
	overlay_sub = Label.new()
	overlay_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_sub.add_theme_font_size_override("font_size", 20)
	overlay_sub.add_theme_color_override("font_color", Color("8c5a32"))
	box.add_child(overlay_sub)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var again := Button.new()
	again.text = "Back to the bench"
	again.custom_minimum_size = Vector2(250, 60)
	again.pressed.connect(func() -> void: exited.emit())
	buttons.add_child(again)
	next_button = Button.new()
	next_button.text = "Next gadget"
	next_button.custom_minimum_size = Vector2(220, 60)
	next_button.add_theme_stylebox_override("normal", _primary_box(MOSS))
	next_button.add_theme_stylebox_override("hover", _primary_box(MOSS.lightened(0.1)))
	next_button.add_theme_stylebox_override("pressed", _primary_box(MOSS.darkened(0.15)))
	next_button.add_theme_color_override("font_color", CREAM)
	next_button.add_theme_color_override("font_hover_color", CREAM)
	next_button.pressed.connect(func() -> void: next_requested.emit())
	buttons.add_child(next_button)


func _build_intro() -> void:
	var parts := _card_shell()
	intro = parts[0]
	var box: VBoxContainer = parts[1]
	var title := Label.new()
	title.text = "How to fix a gadget"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Paint.bold())
	title.add_theme_font_size_override("font_size", 34)
	title.add_theme_color_override("font_color", INK)
	box.add_child(title)
	var rows := [
		["1", "Follow the glow. A pulsing ring and a fingertip show what to touch next."],
		["2", "The card at the bottom says TAP, DRAG, RUB or PRESS, and tracks your steps."],
		["3", "New parts wait in the tray on the right. Drag them into the glowing socket."],
		["4", "Stuck? Press Hint. Nothing can break or fall off the bench."],
	]
	for row in rows:
		var line := HBoxContainer.new()
		line.add_theme_constant_override("separation", 14)
		var num := Label.new()
		num.text = row[0]
		num.custom_minimum_size = Vector2(40, 40)
		num.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		num.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		num.add_theme_font_override("font", Paint.bold())
		num.add_theme_font_size_override("font_size", 22)
		num.add_theme_color_override("font_color", CREAM)
		var bg := StyleBoxFlat.new()
		bg.bg_color = Color("e07a5f")
		bg.set_corner_radius_all(20)
		num.add_theme_stylebox_override("normal", bg)
		line.add_child(num)
		var text := Label.new()
		text.text = row[1]
		text.custom_minimum_size = Vector2(620, 0)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_font_size_override("font_size", 20)
		text.add_theme_color_override("font_color", INK)
		line.add_child(text)
		box.add_child(line)
	var go := Button.new()
	go.text = "Let's fix it"
	go.custom_minimum_size = Vector2(260, 62)
	go.size_flags_horizontal = SIZE_SHRINK_CENTER
	go.add_theme_stylebox_override("normal", _primary_box(Color("e07a5f")))
	go.add_theme_stylebox_override("hover", _primary_box(Color("e07a5f").lightened(0.1)))
	go.add_theme_stylebox_override("pressed", _primary_box(Color("e07a5f").darkened(0.15)))
	go.add_theme_color_override("font_color", CREAM)
	go.add_theme_color_override("font_hover_color", CREAM)
	go.pressed.connect(func() -> void:
		audio.play("ui")
		_dismiss_intro()
	)
	box.add_child(go)


func _primary_box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(18)
	box.border_width_bottom = 5
	box.border_color = color.darkened(0.3)
	box.content_margin_left = 18
	box.content_margin_right = 18
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	return box
