extends Control

signal exited
signal next_requested

const Reach = preload("res://scripts/reach.gd")
const RepairSession = preload("res://scripts/repair_session.gd")
const RepairBoard = preload("res://scripts/repair_board.gd")
const DeviceArt = preload("res://scripts/device_art.gd")
const AudioFx = preload("res://scripts/audio_fx.gd")
const Paint = preload("res://scripts/paint.gd")
const StoryScene = preload("res://scripts/story_scene.gd")

const INK := Color("3a2e26")
const CREAM := Color("f6ebd7")
const AMBER := Color("f2b950")
const MOSS := Color("6e8b74")
const MAT := Rect2(24, 96, 800, 600)
const ORGANIZER := Rect2(848, 96, 408, 600)
const CARD := Rect2(40, 584, 768, 102)
const RACK_PANEL := Rect2(30, 100, 116, 408)
const STEP_LABELS := {
	"unscrew": "Unscrew",
	"open_shell": "Open",
	"clean": "Clean",
	"diagnose": "Test",
	"swap_parts": "Swap",
	"place_sticker": "Badge",
	"close_shell": "Close",
	"rescrew": "Screws",
	"power_on": "Power",
}
const RACK := ["phillips", "torx", "pry", "probe"]
const RACK_LABELS := {"phillips": "Phillips", "torx": "Torx", "pry": "Pry", "probe": "Tester"}
## How far a screw must turn, how far to drag to pry or pull, and how long to hold.
const TWIST_NEEDED := TAU * 0.85
const PRY_DISTANCE := 80.0
const PULL_DISTANCE := 70.0
const SWIPE_DISTANCE := 60.0
const SCRUB_PER_PIXEL := 1.0 / 260.0
const HOLD_BADGE := 0.6
const HOLD_POWER := 0.5
## Pointers stay hidden after the first repair until the player pauses this long.
const IDLE_BEFORE_HELP := 6.0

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
var star_row: Control
var next_button: Button
var intro: Control
var arrival: Control
var arrival_title: Label
var arrival_note: Label
var arrival_problem: Label
var arrival_portrait: Control
var story: Control
var thanks_label: Label
var pending_intro := false
var shake_offset := Vector2.ZERO
var celebrating := false
var pulse := 0.0
var anim_t := 0.0
var toast_text := ""
var toast_until := 0.0
var boost_until := 0.0
var power_time := -1.0
var flyers := {}
var tutorial := false
var last_progress := 0.0
var earned_stars := 3
var _celebrate_tween: Tween

# Gesture state. One finger does one thing at a time.
var pointer := Vector2.ZERO
var pressing := false
var gesture := ""
var gesture_id := ""
var gesture_start := Vector2.ZERO
var last_angle := 0.0
var has_angle := false
var hold_time := 0.0
var drag_rect := Rect2()
var grab_offset := Vector2.ZERO

# Per-repair progress the session does not need to know about.
var twist := {}
var seated := {}
var dirt := {}
var readings := {}
var sticker_loose := false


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
	_build_arrival()


func start(p_device: Dictionary, p_layout: Dictionary, p_steps: Array) -> void:
	if _celebrate_tween != null and _celebrate_tween.is_valid():
		_celebrate_tween.kill()
	device = p_device
	layout = p_layout
	session = RepairSession.new(p_device, p_steps)
	celebrating = false
	power_time = -1.0
	flyers.clear()
	twist.clear()
	seated.clear()
	readings.clear()
	dirt.clear()
	for id in device.get("grime", []):
		dirt[str(id)] = 1.0
	sticker_loose = false
	_end_gesture()
	toast_text = ""
	overlay.visible = false
	title_label.text = str(device.get("name", ""))
	visible = true
	var progress := get_node_or_null("/root/Progress")
	pending_intro = progress != null and not bool(progress.get("intro_seen"))
	var owner := StoryScene.owner_of(device)
	if owner.is_empty():
		arrival.visible = false
		intro.visible = pending_intro
	else:
		_fill_arrival(owner)
		arrival.visible = true
		intro.visible = false
	# Full pointers until the player has finished one gadget; after that, only when stuck.
	tutorial = progress == null or progress.completed.is_empty()
	last_progress = anim_t
	_refresh_hint()
	queue_redraw()


func _process(delta: float) -> void:
	if not visible or session == null:
		return
	anim_t += delta
	pulse = 0.5 + 0.5 * sin(anim_t * 4.5)
	if arrival.visible:
		arrival_portrait.queue_redraw()
	if pressing and (gesture == "press_badge" or gesture == "hold_power"):
		hold_time += delta
		if gesture == "press_badge" and hold_time >= HOLD_BADGE:
			_finish_badge()
		elif gesture == "hold_power" and hold_time >= HOLD_POWER:
			_finish_power()
	queue_redraw()


func _now() -> float:
	return anim_t


## Called for Android Back. The how-to card closes first; otherwise leave the bench.
func go_back() -> void:
	if arrival.visible:
		_dismiss_arrival()
		return
	if intro.visible:
		_dismiss_intro()
		return
	audio.play("ui")
	exited.emit()


func _dismiss_arrival() -> void:
	arrival.visible = false
	intro.visible = pending_intro
	last_progress = _now()


func _dismiss_intro() -> void:
	intro.visible = false
	var progress := get_node_or_null("/root/Progress")
	if progress != null:
		progress.intro_seen = true
		progress.save_data()
	last_progress = _now()


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if session == null or celebrating or overlay.visible or intro.visible or arrival.visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = event.position
		if event.pressed:
			pressing = true
			_press(event.position)
		else:
			pressing = false
			_release()
		accept_event()
	elif event is InputEventMouseMotion and pressing:
		var from := pointer
		pointer = event.position
		_move(from, event.position)
		queue_redraw()
		accept_event()


func _press(point: Vector2) -> void:
	_end_gesture()
	gesture_start = point
	# The tool rack works at every step.
	for name in RACK:
		if Reach.rect(layout["tools"][name]).has_point(point):
			_pick_tool(name)
			return
	var step: String = session.current_step()

	# Screws: seated ones twist in place; ones in the dish are tapped to seat them first.
	if step == "rescrew":
		for id in seated.keys():
			if not session.screws_in.get(id, false) and Reach.rect(layout["screws"][id]).has_point(point):
				_begin_twist(id)
				return
	# A loose badge waits on its spot to be pressed down.
	if step == "place_sticker" and sticker_loose and Reach.rect(layout["slots"][session.sticker_slot()]).has_point(point):
		gesture = "press_badge"
		hold_time = 0.0
		return
	# Scrubbing works anywhere on the board, so a rub that starts just outside a smudge still counts.
	if step == "clean" and MAT.has_point(point):
		gesture = "scrub"
		_scrub(point, point)
		return

	var targets: Array = RepairBoard.targets_for(device, layout, session)
	var hit := Reach.hit_id(point, targets)
	if hit.is_empty():
		_missed(point)
		return
	if hit.begins_with("screw_"):
		var id := hit.trim_prefix("screw_")
		if step == "unscrew":
			_begin_twist(id)
		else:
			_seat_screw(id)
	elif hit == "shell":
		if step == "open_shell" and session.tool != "pry":
			_slip("The lid is clipped shut. Pick up the pry tool first.")
			return
		gesture = "pry" if step == "open_shell" else "close"
		gesture_id = hit
	elif hit.begins_with("probe_"):
		_probe(hit.trim_prefix("probe_"))
	elif hit.begins_with("broken_"):
		gesture = "pull"
		gesture_id = hit.trim_prefix("broken_")
	elif hit.begins_with("good_") or hit == "sticker":
		for target in targets:
			if str(target["id"]) == hit:
				gesture = "drag"
				gesture_id = hit
				drag_rect = target["rect"]
				grab_offset = point - drag_rect.position
				break
		if hit.begins_with("good_"):
			session.hold_good(hit.trim_prefix("good_"))
		else:
			session.hold_sticker()
		audio.play("ui")
	elif hit == "power":
		gesture = "hold_power"
		hold_time = 0.0


func _move(from: Vector2, to: Vector2) -> void:
	match gesture:
		"twist":
			_twist_to(to)
		"scrub":
			_scrub(from, to)
		"pry":
			if gesture_start.distance_to(to) >= PRY_DISTANCE:
				_end_gesture()
				if session.open_shell():
					_progress_made()
					_juice(Reach.rect(layout["shell"]).get_center(), "pop")
		"close":
			if gesture_start.distance_to(to) >= SWIPE_DISTANCE:
				_end_gesture()
				if session.close_shell():
					_progress_made()
					_juice(Reach.rect(layout["shell"]).get_center(), "snap")
		"pull":
			if gesture_start.distance_to(to) >= PULL_DISTANCE:
				var id := gesture_id
				_end_gesture()
				var slot: String = session.part_slot(id)
				if session.remove_broken(id):
					_progress_made()
					var from_c: Vector2 = Reach.rect(layout["slots"][slot]).get_center()
					_fly("broken_%s" % id, from_c, Reach.rect(layout["tray"]["discard"]).get_center())
					_juice(from_c, "pop")
		"drag":
			var playfield: Rect2 = Reach.rect(layout["playfield"])
			drag_rect.position = Reach.clamp_top_left(to - grab_offset, drag_rect.size, playfield)
		"press_badge", "hold_power":
			# Sliding off the button cancels the hold.
			var area: Rect2 = Reach.rect(layout["power"]) if gesture == "hold_power" else Reach.rect(layout["slots"][session.sticker_slot()])
			if not area.grow(20).has_point(to):
				_end_gesture()


func _release() -> void:
	if gesture == "drag":
		var drop := drag_rect.get_center()
		var id := gesture_id
		if id.begins_with("good_"):
			var part_id := id.trim_prefix("good_")
			var slot_name: String = session.part_slot(part_id)
			if _near_slot(drop, slot_name) and session.place_good(part_id, slot_name):
				_progress_made()
				_juice(Reach.rect(layout["slots"][slot_name]).get_center(), "snap")
			else:
				_slip("Almost. That part fits the socket the dead one came out of.")
			session.release_hold()
		elif id == "sticker":
			if _near_slot(drop, session.sticker_slot()):
				sticker_loose = true
				_progress_made()
				audio.play("ui")
			else:
				_slip("The badge has one spot, marked with a dashed outline.")
			session.release_hold()
	elif gesture == "twist" and absf(float(twist.get(gesture_id, 0.0))) < 0.15 and pointer.distance_to(gesture_start) < 12.0:
		# A plain tap on a screw: explain the motion instead of doing nothing.
		_toast("Twist it: circle your finger around the screw.")
		boost_until = _now() + 2.5
	elif gesture == "pry" or gesture == "close":
		if pointer.distance_to(gesture_start) < 12.0:
			_toast("Drag to pry the lid up." if gesture == "pry" else "Swipe the lid shut.")
			boost_until = _now() + 2.5
	elif gesture == "pull" and pointer.distance_to(gesture_start) < 12.0:
		_toast("Drag the dead part out of its socket.")
		boost_until = _now() + 2.5
	_end_gesture()
	_refresh_hint()
	queue_redraw()


func _end_gesture() -> void:
	gesture = ""
	gesture_id = ""
	has_angle = false
	hold_time = 0.0


func _pick_tool(name: String) -> void:
	# Tapping the tool in hand puts it back.
	session.pick_tool("hand" if session.tool == name else name)
	audio.play("tick")
	queue_redraw()


func _missed(point: Vector2) -> void:
	var step: String = session.current_step()
	if step == "swap_parts":
		for slot in session.sockets():
			var part: Dictionary = session.part_in(slot)
			if not bool(part.get("faulty", false)) and Reach.rect(layout["slots"][slot]).has_point(point):
				_slip("That %s tested fine. Leave it in." % str(part.get("name", "part")))
				return
	if _over_tray(point) and step != "swap_parts" and step != "place_sticker":
		_toast("New parts wait in the tray until the old ones are out.")


func _begin_twist(id: String) -> void:
	var need: String = session.screw_head(id)
	if session.tool != need:
		var shape := "star-shaped" if need == "torx" else "cross-shaped"
		_slip("That screw has a %s head. It needs the %s driver." % [shape, RACK_LABELS[need]])
		return
	gesture = "twist"
	gesture_id = id
	twist[id] = float(twist.get(id, 0.0))


func _twist_to(point: Vector2) -> void:
	var c: Vector2 = Reach.rect(layout["screws"][gesture_id]).get_center()
	var offset := point - c
	if offset.length() < 10.0:
		return
	var a := offset.angle()
	if has_angle:
		var d := wrapf(a - last_angle, -PI, PI)
		var before := absf(float(twist[gesture_id]))
		twist[gesture_id] = float(twist[gesture_id]) + d
		var after := absf(float(twist[gesture_id]))
		if int(after / (PI * 0.5)) != int(before / (PI * 0.5)):
			audio.play("tick")
	last_angle = a
	has_angle = true
	if absf(float(twist[gesture_id])) >= TWIST_NEEDED:
		var id := gesture_id
		_end_gesture()
		twist.erase(id)
		var home: Vector2 = Reach.rect(layout["screws"][id]).get_center()
		var dish: Vector2 = Reach.rect(layout["screw_dish"][id]).get_center()
		if session.current_step() == "unscrew" and session.unscrew(id):
			_progress_made()
			_fly("screw_%s" % id, home, dish)
			_juice(home, "unscrew")
		elif session.rescrew(id):
			seated.erase(id)
			_progress_made()
			_juice(home, "snap")


func _seat_screw(id: String) -> void:
	if seated.has(id):
		return
	seated[id] = true
	_fly("screw_%s" % id, Reach.rect(layout["screw_dish"][id]).get_center(), Reach.rect(layout["screws"][id]).get_center())
	audio.play("tick")
	_progress_made()


func _scrub(from: Vector2, to: Vector2) -> void:
	var moved := maxf(from.distance_to(to), 6.0)
	for id in dirt.keys():
		if session.grime_done.get(id, false):
			continue
		if Reach.rect(layout["grime"][id]).grow(12).has_point(to):
			dirt[id] = float(dirt[id]) - moved * SCRUB_PER_PIXEL
			if float(dirt[id]) <= 0.0 and session.clean(id):
				dirt[id] = 0.0
				_progress_made()
				_juice(Reach.rect(layout["grime"][id]).get_center(), "wipe")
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
	var at: Vector2 = Reach.rect(layout["slots"][slot]).get_center()
	_juice(at, "buzz" if reading == "dead" else "beep")


func _finish_badge() -> void:
	_end_gesture()
	if session.place_sticker(session.sticker_slot()):
		sticker_loose = false
		_progress_made()
		_juice(Reach.rect(layout["slots"][session.sticker_slot()]).get_center(), "snap")
		_refresh_hint()


func _finish_power() -> void:
	_end_gesture()
	pressing = false
	if session.power_on():
		_celebrate()


func _slip(text: String) -> void:
	session.note_slip()
	_toast(text)
	boost_until = _now() + 3.0


func _progress_made() -> void:
	last_progress = _now()
	boost_until = 0.0
	_refresh_hint()


func _over_tray(point: Vector2) -> bool:
	for key in layout["tray"].keys():
		if Reach.rect(layout["tray"][key]).has_point(point):
			return true
	return false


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


func _juice(at: Vector2, kind: String) -> void:
	audio.play(kind)
	particles.position = at
	particles.color = Color("ffe1a8") if kind != "wipe" else Color("e8dcc6")
	if kind == "buzz":
		particles.color = Color("e07a5f")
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
	earned_stars = session.stars()
	var progress := get_node_or_null("/root/Progress")
	if progress != null:
		progress.mark_complete(str(device.get("id", "")), earned_stars)
	var body: Rect2 = Reach.rect(layout["device_body"])
	audio.play("power")
	confetti.position = body.get_center() + Vector2(0, -40)
	confetti.restart()
	overlay_label.text = "%s works again!" % str(device.get("name", "It"))
	var owner := StoryScene.owner_of(device)
	story.device = device
	story.t = 0.0
	story.visible = not owner.is_empty()
	thanks_label.visible = not owner.is_empty()
	if not owner.is_empty():
		thanks_label.text = "\"%s\"\n— %s" % [str(owner.get("thanks", "")), str(owner.get("name", ""))]
	overlay_sub.text = _result_text()
	star_row.set_meta("stars", earned_stars)
	star_row.queue_redraw()
	next_button.visible = _has_unrepaired_other()
	_celebrate_tween = create_tween()
	_celebrate_tween.tween_interval(1.4)
	_celebrate_tween.tween_callback(func() -> void:
		if visible and celebrating:
			overlay.visible = true
	)


func _result_text() -> String:
	var lines: Array = []
	if earned_stars < 3:
		if session.hints_used > 0:
			lines.append("Fix it without pressing Hint for another star.")
		if session.slips >= 3:
			lines.append("Pick the right tool first time for another star.")
	var catalog := get_node_or_null("/root/Catalog")
	var progress := get_node_or_null("/root/Progress")
	if catalog != null and progress != null:
		var total: int = catalog.devices.size()
		var done := 0
		for d in catalog.devices:
			if progress.is_complete(str(d.get("id", ""))):
				done += 1
		lines.append("Every gadget on the bench is fixed. Lovely work." if done >= total else "%d of %d gadgets fixed." % [done, total])
	return "\n".join(lines)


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
	toast_until = _now() + 3.0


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


func _count_false(flags: Dictionary) -> int:
	var n := 0
	for v in flags.values():
		if not v:
			n += 1
	return n


## The verb and sentence on the instruction card. It says what to do, not where:
## pointers only appear when the player pauses, slips, or asks.
func _instruction() -> Dictionary:
	var step: String = session.current_step()
	match step:
		"unscrew":
			return {"verb": "TWIST", "text": "Unscrew it. Match each driver to the screw head.  (%d left)" % _count_false(session.screws_out)}
		"open_shell":
			return {"verb": "PRY", "text": "Pry the lid open: pry tool, then drag on the case."}
		"clean":
			return {"verb": "SCRUB", "text": "Scrub the dust off the board.  (%d left)" % _count_false(session.grime_done)}
		"diagnose":
			var dead := 0
			for slot in readings.keys():
				if readings[slot] == "dead":
					dead += 1
			return {"verb": "TEST", "text": "Find the dead part: touch each part with the tester.  (%d found)" % dead}
		"swap_parts":
			for part in device.get("parts", []):
				if not session.broken_out.get(str(part.get("id", "")), false):
					return {"verb": "PULL", "text": "Pull the dead %s out of its socket." % str(part.get("name", "part"))}
			for part in device.get("parts", []):
				if not session.installed.get(str(part.get("id", "")), false):
					return {"verb": "DRAG", "text": "Fit the new %s from the tray." % str(part.get("name", "part"))}
		"place_sticker":
			if sticker_loose:
				return {"verb": "HOLD", "text": "Press and hold the badge to stick it down."}
			return {"verb": "DRAG", "text": "Set the %s on its spot." % str(device["sticker"].get("name", "badge"))}
		"close_shell":
			return {"verb": "SWIPE", "text": "All fixed inside. Swipe the lid shut."}
		"rescrew":
			return {"verb": "TWIST", "text": "Screws back in: tap one in the dish, then twist it home.  (%d left)" % _count_false(session.screws_in)}
		"power_on":
			return {"verb": "HOLD", "text": "Press and hold Power."}
	return {"verb": "DONE", "text": "%s works again." % str(device.get("name", "It"))}


func _on_hint_pressed() -> void:
	audio.play("ui")
	if session != null and not session.is_complete():
		session.note_hint()
	boost_until = _now() + 4.0
	var need: String = session.tool_for_step()
	if need != "hand" and session.tool != need:
		_toast("You'll need the %s from the rack on the left." % RACK_LABELS[need])
	else:
		_toast(str(session.hint().get("text", "")))
	queue_redraw()


func _on_reset_pressed() -> void:
	if session == null:
		return
	_end_gesture()
	var result: String = session.reset_parts()
	audio.play("ui")
	if result == "sealed":
		_toast("The lid is closed, so the new parts stay put.")
	elif result == "returned" or sticker_loose:
		sticker_loose = false
		_toast("New parts are back in the tray.")
	else:
		_toast("Nothing to put back yet.")
	_refresh_hint()
	queue_redraw()


func _guide_on() -> bool:
	if session == null or session.is_complete() or celebrating:
		return false
	return tutorial or _now() < boost_until or _now() - last_progress > IDLE_BEFORE_HELP


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if session == null or layout.is_empty():
		return
	_draw_room()
	draw_set_transform(shake_offset, 0.0, Vector2.ONE)
	_draw_mat()
	_draw_rack()
	_draw_organizer()
	var body: Rect2 = Reach.rect(layout["device_body"])
	var opened: bool = session.shell_open and not session.shell_closed
	if session.powered:
		Paint.glow(self, body.get_center(), 420, Color(1.0, 0.86, 0.5, 0.35 * minf(1.0, (_now() - power_time) * 2.0)))
	DeviceArt.draw(self, device, body, opened, session.powered, anim_t)
	if gesture == "pry":
		_draw_pry_gap(body)
	if opened:
		_draw_interior()
	_draw_screws()
	_draw_tray_tokens()
	_draw_power()
	_draw_flyers()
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
		# Show the tool doing the work, held just above the fingertip.
		_draw_tool(Rect2(pointer + Vector2(-50, -96), Vector2(100, 80)), session.tool, true)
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


func _draw_rack() -> void:
	Paint.soft_shadow(self, RACK_PANEL, 14, Vector2(0, 5), 8, 0.3)
	Paint.round_rect(self, RACK_PANEL, 14, Color("6b4a32"), Color("5a3d29"))
	for i in 7:
		for k in 2:
			draw_circle(RACK_PANEL.position + Vector2(20 + k * 76, 16 + i * 62), 3, Color(0, 0, 0, 0.25))
	for name in RACK:
		var r: Rect2 = Reach.rect(layout["tools"][name])
		var active: bool = session.tool == name
		if active:
			Paint.round_rect(self, r.grow(2), 12, AMBER.lightened(0.3), AMBER)
			Paint.round_outline(self, r.grow(2), 12, Color("a0452f"), 2.5)
		else:
			Paint.round_rect(self, r, 12, Color("7d5a3e"), Color("6b4a32"))
		_draw_tool(Rect2(r.position + Vector2(6, 4), Vector2(r.size.x - 12, r.size.y - 26)), name, active)
		Paint.text_center(self, Rect2(r.position + Vector2(0, r.size.y - 24), Vector2(r.size.x, 20)), str(RACK_LABELS[name]), 14, INK if active else CREAM, true)


## Draws a tool lying across the given box, pointing right.
func _draw_tool(r: Rect2, name: String, lifted: bool) -> void:
	var cy := r.get_center().y
	if lifted:
		Paint.soft_shadow(self, r.grow(-14), 10, Vector2(4, 6), 6, 0.25)
	match name:
		"phillips", "torx":
			var handle := Color("d9534f") if name == "phillips" else Color("5b8fb0")
			var grip := Rect2(r.position.x + 4, cy - 12, 40, 24)
			Paint.round_rect(self, grip, 10, handle.lightened(0.15), handle.darkened(0.15))
			for i in 3:
				draw_line(Vector2(grip.position.x + 10 + i * 9, grip.position.y + 4), Vector2(grip.position.x + 10 + i * 9, grip.end.y - 4), handle.darkened(0.35), 2.0)
			draw_line(Vector2(grip.end.x, cy), Vector2(r.end.x - 12, cy), Color("cfc8be"), 5.0, true)
			var tip := Vector2(r.end.x - 8, cy)
			if name == "torx":
				draw_colored_polygon(Paint.star_points(tip, 9, 5, 6), Color("8e8780"))
			else:
				draw_line(tip + Vector2(-7, 0), tip + Vector2(7, 0), Color("8e8780"), 3.0)
				draw_line(tip + Vector2(0, -7), tip + Vector2(0, 7), Color("8e8780"), 3.0)
		"pry":
			var pts := PackedVector2Array([
				Vector2(r.position.x + 6, cy - 8), Vector2(r.end.x - 22, cy - 6),
				Vector2(r.end.x - 4, cy), Vector2(r.end.x - 22, cy + 6), Vector2(r.position.x + 6, cy + 8),
			])
			draw_colored_polygon(pts, Color("e2a23b"))
			var rim := pts.duplicate()
			rim.append(pts[0])
			draw_polyline(rim, Color("8c5a32"), 2.0, true)
		"probe":
			var meter := Rect2(r.position.x + 4, cy - 18, 30, 36)
			Paint.round_rect(self, meter, 6, Color("f2cc8f"), Color("d9b06a"))
			draw_rect(Rect2(meter.position + Vector2(5, 6), Vector2(20, 11)), Color("2f3d4c"))
			draw_line(meter.position + Vector2(9, 12), meter.position + Vector2(20, 9), Color("9cc5a1"), 2.0)
			draw_polyline(PackedVector2Array([meter.end - Vector2(4, 10), Vector2(meter.end.x + 10, cy + 12), Vector2(meter.end.x + 18, cy)]), Color("3a2e26"), 2.0, true)
			Paint.round_rect(self, Rect2(meter.end.x + 14, cy - 5, r.end.x - meter.end.x - 30, 10), 5, Color("d9534f"), Color("b03a36"))
			draw_line(Vector2(r.end.x - 16, cy), Vector2(r.end.x - 4, cy), Color("cfc8be"), 3.0, true)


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
		var dish := Rect2(866, 510, 356, 178)
		Paint.text_left(self, Vector2(874, 500), "Screw dish", 16, Color("6b4a2c"), -1, true)
		Paint.soft_shadow(self, dish, 30, Vector2(0, 5), 8, 0.3)
		Paint.round_rect(self, dish, 30, Color("d8d3cc"), Color("9e978f"))
		Paint.round_rect(self, dish.grow(-8), 24, Color("8e8780"), Color("b9b2aa"))
		Paint.round_outline(self, dish, 30, Color("6d6660"), 2.0)


func _well(r: Rect2, color: Color) -> void:
	Paint.round_rect(self, r, 16, color.darkened(0.18), color)
	draw_rect(Rect2(r.position + Vector2(10, 2), Vector2(r.size.x - 20, 6)), Color(0, 0, 0, 0.14))
	Paint.round_outline(self, r, 16, color.darkened(0.4), 2.0)


## While prying, a dark gap opens along the top of the case as the finger drags.
func _draw_pry_gap(body: Rect2) -> void:
	var k := clampf(gesture_start.distance_to(pointer) / PRY_DISTANCE, 0.0, 1.0)
	var y := body.position.y + 54
	draw_line(Vector2(body.position.x + 40, y), Vector2(body.end.x - 40, y), Color(0.08, 0.05, 0.03, 0.4 + 0.5 * k), 2.0 + 8.0 * k)
	draw_line(Vector2(body.position.x + 40, y - 4 - 6 * k), Vector2(body.end.x - 40, y - 4 - 6 * k), Color(1, 1, 1, 0.25), 2.0)


func _draw_interior() -> void:
	var step: String = session.current_step()
	for slot in session.sockets():
		var part: Dictionary = session.part_in(slot)
		var rect: Rect2 = Reach.rect(layout["slots"][slot])
		_draw_socket(rect)
		var id := str(part.get("id", ""))
		var part_name := str(part.get("name", ""))
		var faulty := bool(part.get("faulty", false))
		var reading := str(readings.get(slot, ""))
		var chip_rect := rect.grow(-12)
		if gesture == "pull" and gesture_id == id:
			var pull := (pointer - gesture_start).limit_length(PULL_DISTANCE * 0.6)
			chip_rect.position += pull
		if faulty and session.installed.get(id, false):
			_draw_chip(chip_rect, part_name, "new")
		elif faulty and session.broken_out.get(id, false):
			Paint.text_center(self, rect, part_name, 15, Color(1, 1, 1, 0.45))
		elif not flyers.has("broken_%s" % id):
			# Until it is tested, a dead part looks just like a healthy one.
			var state := "unknown"
			if reading == "dead":
				state = "broken"
			elif reading == "ok":
				state = "ok"
			_draw_chip(chip_rect, part_name, state)
		# The reading belongs to the old part; it goes once that part is pulled.
		var replaced: bool = faulty and session.broken_out.get(id, false)
		if not reading.is_empty() and not replaced and not session.shell_closed:
			_draw_reading(rect, reading)
	if session.has_sticker():
		var spot: Rect2 = Reach.rect(layout["slots"]["slot_sticker"])
		if session.sticker_on:
			_draw_badge(spot.get_center(), 40, str(device["sticker"].get("name", "")))
		elif sticker_loose:
			var squash := clampf(hold_time / HOLD_BADGE, 0.0, 1.0) if gesture == "press_badge" else 0.0
			_draw_badge(spot.get_center() + Vector2(0, -6 + 6 * squash), 42 - 2 * squash, str(device["sticker"].get("name", "")), 0.25 * (1.0 - squash))
			if gesture == "press_badge":
				draw_arc(spot.get_center(), 54, -PI * 0.5, -PI * 0.5 + TAU * squash, 40, AMBER, 6.0, true)
		else:
			Paint.dashed_round_rect(self, spot.grow(-8), 16, Color(1, 1, 1, 0.35), 2.5)
			_draw_star(spot.get_center(), 22, Color(1, 1, 1, 0.18))
	for grime_id in device.get("grime", []):
		var key := str(grime_id)
		if session.grime_done.get(key, false):
			continue
		_draw_dust(Reach.rect(layout["grime"][key]), key.hash(), clampf(float(dirt.get(key, 1.0)), 0.15, 1.0))


func _draw_reading(rect: Rect2, reading: String) -> void:
	var dead := reading == "dead"
	var pill := Rect2(rect.position + Vector2(rect.size.x * 0.5 - 40, -16), Vector2(80, 28))
	var col := Color("c0563f") if dead else MOSS
	Paint.round_rect(self, pill, 14, col.lightened(0.1), col.darkened(0.1))
	Paint.text_center(self, pill, "DEAD" if dead else "OK", 16, CREAM, true)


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
	elif state == "unknown" or state == "ok":
		base = Color("b9a17c")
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


func _draw_badge(c: Vector2, radius: float, label: String, tilt: float = 0.0) -> void:
	Paint.soft_shadow(self, Rect2(c - Vector2(radius, radius), Vector2(radius, radius) * 2.0), radius, Vector2(0, 4 + 10 * tilt), 6, 0.3)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-20, radius * 0.6), c + Vector2(-34, radius + 22), c + Vector2(-14, radius + 14), c + Vector2(-4, radius + 26)]), Color("c0563f"))
	draw_colored_polygon(PackedVector2Array([c + Vector2(20, radius * 0.6), c + Vector2(34, radius + 22), c + Vector2(14, radius + 14), c + Vector2(4, radius + 26)]), Color("c0563f"))
	draw_circle(c, radius, Color("e6a23c"))
	draw_circle(c, radius * 0.82, Color("f8d77c"))
	_draw_star(c, radius * 0.55, Color("e07a5f"))
	if not label.is_empty():
		Paint.text_center(self, Rect2(c + Vector2(-90, radius + 26), Vector2(180, 22)), label, 15, INK, true)


func _draw_star(c: Vector2, radius: float, color: Color) -> void:
	draw_colored_polygon(Paint.star_points(c, radius, radius * 0.45, 5), color)


func _draw_dust(r: Rect2, seed_value: int, amount: float) -> void:
	var c := r.get_center()
	for i in 9:
		var ang := Paint.hash01(seed_value + i * 11) * TAU
		var dist := Paint.hash01(seed_value + i * 23) * r.size.x * 0.28
		var rad := (14.0 + Paint.hash01(seed_value + i * 37) * 16.0) * (0.6 + 0.4 * amount)
		draw_circle(c + Vector2(cos(ang), sin(ang)) * dist, rad, Color(0.6, 0.5, 0.38, 0.72 * amount))
	for i in 14:
		if Paint.hash01(seed_value + i * 91) > amount + 0.1:
			continue
		var ang := Paint.hash01(seed_value + i * 53) * TAU
		var dist := Paint.hash01(seed_value + i * 71) * r.size.x * 0.45
		draw_circle(c + Vector2(cos(ang), sin(ang)) * dist, 2.5, Color(0.35, 0.3, 0.24, 0.7))
	# Fluffy curl.
	draw_arc(c + Vector2(6, -4), 12, 0.4, PI * 1.6, 12, Color(0.85, 0.8, 0.7, 0.5 * amount), 2.0, true)


func _draw_cloth(at: Vector2) -> void:
	var r := Rect2(at - Vector2(34, 26), Vector2(68, 52))
	Paint.soft_shadow(self, r, 14, Vector2(4, 8), 6, 0.3)
	Paint.round_rect(self, r, 14, Color("9cc5d9"), Color("7aa7bf"))
	for i in 3:
		draw_line(r.position + Vector2(10, 14 + i * 12), r.position + Vector2(58, 12 + i * 12), Color(1, 1, 1, 0.3), 2.0)


func _draw_screws() -> void:
	for screw_id in device.get("screws", []):
		var key := str(screw_id)
		var head: String = session.screw_head(key)
		var home: Vector2 = Reach.rect(layout["screws"][key]).get_center()
		var dish: Vector2 = Reach.rect(layout["screw_dish"][key]).get_center()
		var flying := flyers.has("screw_%s" % key)
		var turned := float(twist.get(key, 0.0))
		var k := clampf(absf(turned) / TWIST_NEEDED, 0.0, 1.0)
		if not session.screws_out.get(key, false):
			# Turning lifts the screw toward the viewer as it backs out.
			if k > 0.0:
				draw_circle(home + Vector2(2, 4), 22 + 6 * k, Color(0, 0, 0, 0.15 * k))
			Paint.screw(self, home, 21 + 4 * k, turned, head)
			if gesture == "twist" and gesture_id == key:
				draw_arc(home, 34, -PI * 0.5, -PI * 0.5 + TAU * k, 40, AMBER, 5.0, true)
		elif not session.screws_in.get(key, false):
			if seated.has(key):
				if not flying:
					Paint.screw(self, home, 25 - 4 * k, turned, head)
					if k > 0.0 or (gesture == "twist" and gesture_id == key):
						draw_arc(home, 34, -PI * 0.5, -PI * 0.5 + TAU * k, 40, AMBER, 5.0, true)
			else:
				Paint.screw_hole(self, home, 12)
				if not flying:
					Paint.screw(self, dish, 19, float(key.hash() % 5), head)
		elif not flying:
			Paint.screw(self, home, 21, 0.3, head)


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
			if gesture == "drag" and gesture_id == "good_%s" % part_id:
				Paint.dashed_round_rect(self, home.grow(-10), 12, Color(INK, 0.35), 2.0)
			else:
				var ready: bool = session.broken_out.get(part_id, false)
				# The tray only says which part is spare once the fault is found.
				var label := part_name if (ready or not readings.is_empty() or session.current_step() == "done") else "Spare part"
				_draw_chip(home.grow(-18), label, "new" if ready else "waiting")
		if session.broken_out.get(part_id, false) and not flyers.has("broken_%s" % part_id):
			var chip := Rect2(discard.position + Vector2(18, 16 + stacked * 34), Vector2(discard.size.x - 36, 28))
			Paint.round_rect(self, chip, 6, Color("6f5048"), Color("5a3d36"))
			draw_line(chip.position + Vector2(20, 6), chip.position + Vector2(34, 22), Color("2b1a16"), 2.0)
			stacked += 1
	if session.has_sticker() and not session.sticker_on and not sticker_loose and not (gesture == "drag" and gesture_id == "sticker"):
		var well: Rect2 = Reach.rect(layout["tray"]["sticker"])
		_draw_badge(well.get_center() + Vector2(0, -16), 34, str(device["sticker"].get("name", "")))


func _draw_power() -> void:
	if not (str(session.current_step()) == "power_on" or session.powered):
		return
	var power: Rect2 = Reach.rect(layout["power"])
	var live: bool = session.current_step() == "power_on"
	var charge := clampf(hold_time / HOLD_POWER, 0.0, 1.0) if gesture == "hold_power" else 0.0
	if live:
		Paint.glow(self, power.get_center(), 170, Color(0.6, 1.0, 0.6, 0.25 + 0.2 * pulse + 0.4 * charge))
	var press := 6.0 if (not live or charge > 0.0) else 0.0
	var face := Rect2(power.position + Vector2(0, press), power.size - Vector2(0, 6))
	Paint.round_rect(self, Rect2(power.position + Vector2(0, 8), power.size - Vector2(0, 6)), 60, Color("3f5a45"), Color("2f4434"))
	Paint.round_rect(self, face, 60, Color("8fbf8f"), Color("5e8f66"))
	Paint.round_outline(self, face, 60, Color("2f4434"), 2.5)
	var ic := face.position + Vector2(64, face.size.y * 0.5)
	draw_arc(ic, 22, -PI * 0.5 + 0.7, PI * 1.5 - 0.7, 24, CREAM, 6.0, true)
	draw_line(ic + Vector2(0, -30), ic + Vector2(0, -4), CREAM, 6.0, true)
	if charge > 0.0:
		draw_arc(ic, 32, -PI * 0.5, -PI * 0.5 + TAU * charge, 40, Color("e8ffd8"), 5.0, true)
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
			Paint.screw(self, p, 20, k * 8.0, session.screw_head(str(id).trim_prefix("screw_")))
		else:
			_draw_chip(Rect2(p - Vector2(60, 36), Vector2(120, 72)), "", "broken")


## Shown only when the player is new, stuck, slipped, or asked. Points at the rack
## first if the wrong tool is in hand, then shows the motion the step needs.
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
	if step == "place_sticker" and sticker_loose:
		var spot: Rect2 = Reach.rect(layout["slots"][session.sticker_slot()])
		_draw_ripples(spot.get_center(), 1.0)
		_draw_finger(spot.get_center() + Vector2(10, 14))
		return
	if step == "rescrew":
		var sid := target_id.trim_prefix("screw_")
		if seated.has(sid):
			_draw_twist_guide(Reach.rect(layout["screws"][sid]).get_center())
			return
	var rect := Rect2()
	var found := false
	for target in RepairBoard.targets_for(device, layout, session):
		if str(target["id"]) == target_id:
			rect = target["rect"]
			found = true
			break
	if not found:
		return
	var c := rect.get_center()
	if gesture == "" or gesture == "scrub":
		Paint.round_outline(self, rect.grow(4), 18, Color(glow_col, 0.35 + 0.4 * pulse), 4.0)
	if step == "unscrew":
		_draw_twist_guide(c)
	elif step == "open_shell" or step == "close_shell":
		var dir := Vector2(0, -1) if step == "open_shell" else Vector2(0, 1)
		var k := fposmod(anim_t / 1.2, 1.0)
		var start := c - dir * 40
		Paint.dashed_line(self, start, start + dir * 90, Color(glow_col, 0.85), 4.0)
		Paint.arrow_head(self, start + dir * 100, dir, 20, Color(glow_col, 0.95))
		_draw_finger(start + dir * 90 * k + Vector2(10, 10))
	elif step == "clean":
		var k := sin(anim_t * 5.0)
		_draw_cloth(c + Vector2(k * 28, absf(k) * 6))
	elif step == "swap_parts" and target_id.begins_with("broken_"):
		var to: Vector2 = Reach.rect(layout["tray"]["discard"]).get_center()
		var dir := (to - c).normalized()
		Paint.dashed_line(self, c, c + dir * 120, Color(glow_col, 0.85), 4.0, 12.0, 9.0, -anim_t * 40.0)
		Paint.arrow_head(self, c + dir * 130, dir, 20, Color(glow_col, 0.95))
		_draw_finger(c + dir * 60 * fposmod(anim_t / 1.2, 1.0) + Vector2(10, 10))
	elif target_id.begins_with("good_") or target_id == "sticker":
		var dest: Rect2 = Reach.rect(layout["slots"][session.sticker_slot()]) if target_id == "sticker" else Reach.rect(layout["slots"][session.part_slot(target_id.trim_prefix("good_"))])
		Paint.dashed_round_rect(self, dest.grow(-4), 14, Color(glow_col, 0.6 + 0.4 * pulse), 4.0, -anim_t * 40.0)
		var a := c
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
		var k := fposmod(anim_t / 1.6, 1.0)
		var ghost_c: Vector2 = pts[clampi(int(k * 24.0), 0, 24)]
		Paint.round_rect(self, Rect2(ghost_c - Vector2(46, 30), Vector2(92, 60)), 12, Color(1, 0.95, 0.8, 0.55 * (1.0 - k * 0.6)))
		_draw_finger(ghost_c + Vector2(18, 20))
	else:
		if target_id == "power":
			c = rect.position + Vector2(64, rect.size.y * 0.5)
		_draw_ripples(c, 1.4)
		_draw_finger(c + Vector2(14, 18 + 6.0 * sin(anim_t * 6.0)))


func _draw_ripples(c: Vector2, period: float) -> void:
	for i in 2:
		var k := fposmod(anim_t / period + i * 0.5, 1.0)
		draw_arc(c, 18.0 + k * 44.0, 0, TAU, 40, Color(1.0, 0.85, 0.45, (1.0 - k) * 0.9), 4.0, true)


## A fingertip circling the screw with a curved arrow: the twist motion.
func _draw_twist_guide(c: Vector2) -> void:
	var col := Color(1.0, 0.85, 0.45, 0.9)
	draw_arc(c, 40, -PI * 0.3, PI * 1.2, 32, col, 4.0, true)
	var tip := c + Vector2(cos(PI * 1.2), sin(PI * 1.2)) * 40
	Paint.arrow_head(self, tip, Vector2(-sin(PI * 1.2), cos(PI * 1.2)) * -1.0, 16, col)
	var a := -anim_t * 3.0
	_draw_finger(c + Vector2(cos(a), sin(a)) * 40 + Vector2(-4, -4))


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
	var verb_colors := {
		"TWIST": Color("e07a5f"), "PRY": Color("c98a2b"), "SCRUB": Color("9a7b4f"), "TEST": Color("7b6aa8"),
		"PULL": Color("c0563f"), "DRAG": Color("5b8fb0"), "SWIPE": Color("5b8fb0"), "HOLD": MOSS, "DONE": MOSS,
	}
	var vc: Color = verb_colors.get(verb, MOSS)
	var pill := Rect2(CARD.position + Vector2(14, 12), Vector2(92, 36))
	Paint.round_rect(self, pill, 18, vc.lightened(0.1), vc.darkened(0.1))
	Paint.text_center(self, pill, verb, 17, CREAM, true)
	var text := str(info["text"])
	var color := INK
	if _now() < toast_until and not toast_text.is_empty():
		text = toast_text
		color = Color("a0452f")
	Paint.text_left(self, CARD.position + Vector2(118, 37), text, 18, color, CARD.size.x - 128, true)
	# Step tracker.
	var steps := _visible_steps()
	var current: String = session.current_step()
	var cur_index := steps.find(current)
	if current == "done":
		cur_index = steps.size()
	var row := Rect2(CARD.position + Vector2(14, 58), Vector2(CARD.size.x - 28, 30))
	var gap := 4.0
	var w := (row.size.x - gap * (steps.size() - 1)) / float(steps.size())
	for i in steps.size():
		var chip := Rect2(row.position + Vector2(i * (w + gap), 0), Vector2(w, row.size.y))
		var label := str(STEP_LABELS.get(steps[i], steps[i]))
		if i < cur_index:
			Paint.round_rect(self, chip, 15, MOSS.lightened(0.1), MOSS)
			Paint.text_center(self, chip, label, 12, CREAM, true)
		elif i == cur_index:
			Paint.round_rect(self, chip.grow(2.0 * pulse), 16, AMBER.lightened(0.15), AMBER)
			Paint.round_outline(self, chip.grow(2.0 * pulse), 16, Color("a0452f"), 2.0)
			Paint.text_center(self, chip, label, 13, INK, true)
		else:
			Paint.round_outline(self, chip, 15, Color(INK, 0.3), 2.0)
			Paint.text_center(self, chip, label, 12, Color(INK, 0.5))


func _drag_label() -> String:
	if gesture_id == "sticker" and session.has_sticker():
		return str(device["sticker"].get("name", ""))
	if gesture_id.begins_with("good_"):
		var part_id := gesture_id.trim_prefix("good_")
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
	box.add_theme_constant_override("separation", 8)
	story = StoryScene.new()
	story.custom_minimum_size = Vector2(560, 210)
	story.size_flags_horizontal = SIZE_SHRINK_CENTER
	box.add_child(story)
	overlay_label = Label.new()
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.add_theme_font_override("font", Paint.bold())
	overlay_label.add_theme_font_size_override("font_size", 32)
	overlay_label.add_theme_color_override("font_color", INK)
	box.add_child(overlay_label)
	thanks_label = Label.new()
	thanks_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	thanks_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	thanks_label.custom_minimum_size = Vector2(620, 0)
	thanks_label.add_theme_font_size_override("font_size", 19)
	thanks_label.add_theme_color_override("font_color", Color("6b4a2c"))
	box.add_child(thanks_label)
	star_row = Control.new()
	star_row.custom_minimum_size = Vector2(240, 62)
	star_row.set_meta("stars", 3)
	star_row.draw.connect(func() -> void:
		var n := int(star_row.get_meta("stars", 0))
		for i in 3:
			var c := Vector2(star_row.size.x * 0.5 + (i - 1) * 72, 36)
			var lit := i < n
			star_row.draw_colored_polygon(Paint.star_points(c + Vector2(0, 3), 30, 13, 5), Color(0, 0, 0, 0.15))
			star_row.draw_colored_polygon(Paint.star_points(c, 30, 13, 5), Color("f2b950") if lit else Color("ddd0bb"))
	)
	box.add_child(star_row)
	overlay_sub = Label.new()
	overlay_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_sub.add_theme_font_size_override("font_size", 17)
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
		["1", "Pick up tools from the rack on the left. Screws need the driver that fits their head: cross or star."],
		["2", "Use your hands: twist screws out, pry the lid, scrub dust, pull out dead parts."],
		["3", "Dead parts can look fine. Touch each one with the tester to find them."],
		["4", "The card at the bottom says what to do. Stuck? Pause a moment, or press Hint."],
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
		text.custom_minimum_size = Vector2(640, 0)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_font_size_override("font_size", 19)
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


## The owner's note that comes with each gadget. Text comes from the device JSON.
func _build_arrival() -> void:
	var parts := _card_shell()
	arrival = parts[0]
	var box: VBoxContainer = parts[1]
	var top := HBoxContainer.new()
	top.add_theme_constant_override("separation", 22)
	box.add_child(top)
	arrival_portrait = Control.new()
	arrival_portrait.custom_minimum_size = Vector2(150, 190)
	arrival_portrait.mouse_filter = MOUSE_FILTER_IGNORE
	arrival_portrait.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, arrival_portrait.size)
		Paint.round_rect(arrival_portrait, r, 20, Color("f2cc8f"), Color("e2bd87"))
		var owner := StoryScene.owner_of(device)
		var color := Color.html(str(owner.get("color", "c9869a")))
		StoryScene.draw_person(arrival_portrait, Vector2(r.size.x * 0.5, r.size.y - 12), 1.0, color, str(owner.get("name", "")).hash(), anim_t)
	)
	top.add_child(arrival_portrait)
	var text_col := VBoxContainer.new()
	text_col.add_theme_constant_override("separation", 10)
	text_col.custom_minimum_size = Vector2(560, 0)
	top.add_child(text_col)
	arrival_title = Label.new()
	arrival_title.add_theme_font_override("font", Paint.bold())
	arrival_title.add_theme_font_size_override("font_size", 30)
	arrival_title.add_theme_color_override("font_color", INK)
	text_col.add_child(arrival_title)
	arrival_note = Label.new()
	arrival_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arrival_note.custom_minimum_size = Vector2(560, 0)
	arrival_note.add_theme_font_size_override("font_size", 20)
	arrival_note.add_theme_color_override("font_color", INK)
	text_col.add_child(arrival_note)
	var problem_box := PanelContainer.new()
	var ps := StyleBoxFlat.new()
	ps.bg_color = Color("f9dfc9")
	ps.set_corner_radius_all(14)
	ps.content_margin_left = 16
	ps.content_margin_right = 16
	ps.content_margin_top = 10
	ps.content_margin_bottom = 10
	problem_box.add_theme_stylebox_override("panel", ps)
	text_col.add_child(problem_box)
	arrival_problem = Label.new()
	arrival_problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arrival_problem.custom_minimum_size = Vector2(520, 0)
	arrival_problem.add_theme_font_size_override("font_size", 19)
	arrival_problem.add_theme_color_override("font_color", Color("a0452f"))
	problem_box.add_child(arrival_problem)
	var go := Button.new()
	go.text = "Let's take a look"
	go.custom_minimum_size = Vector2(280, 64)
	go.size_flags_horizontal = SIZE_SHRINK_CENTER
	go.add_theme_stylebox_override("normal", _primary_box(MOSS))
	go.add_theme_stylebox_override("hover", _primary_box(MOSS.lightened(0.1)))
	go.add_theme_stylebox_override("pressed", _primary_box(MOSS.darkened(0.15)))
	go.add_theme_color_override("font_color", CREAM)
	go.add_theme_color_override("font_hover_color", CREAM)
	go.pressed.connect(func() -> void:
		audio.play("ui")
		_dismiss_arrival()
	)
	box.add_child(go)


func _fill_arrival(owner: Dictionary) -> void:
	arrival_title.text = "A note from %s" % str(owner.get("name", "a friend"))
	arrival_note.text = str(owner.get("note", ""))
	arrival_problem.text = "What's wrong: \"%s\"" % str(owner.get("problem", ""))
	arrival_portrait.queue_redraw()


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
