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
const Workshop = preload("res://scripts/workshop.gd")
const PolishView = preload("res://scripts/polish_view.gd")
const CleanStage = preload("res://scripts/clean_stage.gd")
const BarleyArt = preload("res://scripts/barley_art.gd")
const TraceStage = preload("res://scripts/trace_stage.gd")
const MatParts = preload("res://scripts/mat_parts.gd")

const INK := Color("3a2e26")
const CREAM := Color("f6ebd7")
const AMBER := Color("f2b950")
const MOSS := Color("6e8b74")
## Portrait bench: a blue cutting mat with the gadget upper-middle. Every piece
## that comes off flies to its own spot around it. Tools sit in a row along the
## bottom, and a sticky note top-right counts progress.
const MAT := Rect2(16, 136, 688, 920)
const NOTE := Rect2(440, 14, 266, 112)
const RACK_PANEL := Rect2(0, 1064, 720, 216)
const CARD := Rect2(16, 1180, 688, 88)
const DISH := Rect2(390, 850, 316, 168)
const MAT_BLUE := Color("3e7c78")
const INK_LINE := Color("3a2a22")
const STEP_LABELS := {
	"unscrew": "Unscrew",
	"face_off": "Front",
	"open_shell": "Open",
	"battery_out": "Battery",
	"unclip_ribbons": "Ribbons",
	"lift_shield": "Shield",
	"clean": "Clean",
	"diagnose": "Test",
	"swap_parts": "Swap",
	"solder": "Solder",
	"place_sticker": "Badge",
	"shield_on": "Shield",
	"clip_ribbons": "Ribbons",
	"battery_in": "Battery",
	"close_shell": "Close",
	"rescrew": "Screws",
	"face_on": "Front",
	"power_on": "Power",
}
const RACK := ["phillips", "torx", "pry", "probe", "iron", "suction"]
const RACK_LABELS := {
	"phillips": "Phillips", "torx": "Torx", "pry": "Pry", "probe": "Tester",
	"iron": "Iron", "suction": "Suction", "sponge": "Sponge", "spray": "Spray",
}
## How far a screw must turn, how far to drag to pry or pull, and how long to hold.
const TWIST_NEEDED := TAU * 0.85
const PRY_DISTANCE := 80.0
const PULL_DISTANCE := 70.0
const SWIPE_DISTANCE := 60.0
const SCRUB_PER_PIXEL := 1.0 / 260.0
const HOLD_BADGE := 0.6
const HOLD_POWER := 0.5
## The suction cup grabs after a short hold; a keyed part seats after a longer one.
const HOLD_SUCTION := 0.35
const HOLD_SEAT := 0.5
const TAP_TIME := 0.3
## Seconds of iron on a joint before the solder flows, and how far a latch flicks.
const SOLDER_TIME := 1.2
const FLICK_DISTANCE := 40.0
const SHIELD_SNAP := 170.0
## Words and pointers stay hidden until the player pauses this long (shorter on
## the very first gadget), slips, or presses Hint.
const IDLE_BEFORE_HELP := 6.0
const IDLE_BEFORE_HELP_FIRST := 2.5
## How far the wrong way a screw is turned before the gentle reminder shows.
const WRONG_WAY_NOTE := PI * 0.6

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
var offer: Control
var polish: Control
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
var earned_coins := 0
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
var wrong_way := 0.0
var drag_rect := Rect2()
var grab_offset := Vector2.ZERO

# Per-repair progress the session does not need to know about.
var twist := {}
var seated := {}
var dirt := {}
var readings := {}
var sticker_loose := false
var heat := {}
var flip_at := {}
## The Barley Brick turns over: face up when it arrives, face down to take apart,
## face up again to power on. turn_at is when it first turns over.
var barley_turn_at := -1.0
## The shared layout as it came in, before a painted gadget moved its own spots.
var base_layout: Dictionary = {}
var barley_side := "face"
var barley_flip_from := ""
var barley_flip_t0 := -10.0
var clean_stage = CleanStage.new()
var trace_stage = TraceStage.new()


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
	_build_offer()
	polish = PolishView.new()
	polish.finished.connect(_on_polished)
	add_child(polish)


func start(p_device: Dictionary, p_layout: Dictionary, p_steps: Array) -> void:
	if _celebrate_tween != null and _celebrate_tween.is_valid():
		_celebrate_tween.kill()
	device = p_device
	base_layout = p_layout
	layout = BarleyArt.adjust_layout(p_layout, p_device) if BarleyArt.is_barley(p_device) else p_layout
	barley_turn_at = -1.0
	barley_side = "face"
	barley_flip_from = ""
	if BarleyArt.is_barley(p_device):
		BarleyArt.warm_up()
	session = RepairSession.new(p_device, p_steps)
	clean_stage.reset()
	trace_stage.reset()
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
	heat.clear()
	flip_at.clear()
	_end_gesture()
	toast_text = ""
	overlay.visible = false
	offer.visible = false
	polish.visible = false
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
	if not arrival.visible:
		barley_turn_at = anim_t + 0.6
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
	if BarleyArt.is_barley(device):
		_turn_barley()
	if pressing and gesture in ["press_badge", "hold_power", "suction", "seat", "solder", "latch"]:
		hold_time += delta
		if gesture == "press_badge" and hold_time >= HOLD_BADGE:
			_finish_badge()
		elif gesture == "hold_power" and hold_time >= HOLD_POWER:
			_finish_power()
		elif gesture == "seat" and hold_time >= HOLD_SEAT:
			_finish_seat()
		elif gesture == "solder":
			_heat_joint(delta)
	if clean_stage.wants_draw() or str(session.current_step()) == "clean":
		clean_stage.tick(delta, session)
	elif session.has_traces() and session.current_step() == "solder":
		trace_stage.tick(delta, gesture == "trace" and pressing)
	# A joint left alone cools slowly; nothing is lost, it just needs warming again.
	for id in heat.keys():
		if not (gesture == "solder" and gesture_id == id) and not session.joints.get(id, false):
			heat[id] = maxf(0.0, float(heat[id]) - delta * 0.35)
	queue_redraw()


func _now() -> float:
	return anim_t


## Called for Android Back. The how-to card closes first; otherwise leave the bench.
func go_back() -> void:
	if polish.visible:
		polish.go_back()
		return
	if offer.visible:
		_skip_polish()
		return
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
	# A moment to see it face up, then it turns over to be opened from the back.
	barley_turn_at = _now() + 0.6


func _dismiss_intro() -> void:
	intro.visible = false
	var progress := get_node_or_null("/root/Progress")
	if progress != null:
		progress.intro_seen = true
		progress.save_data()
	last_progress = _now()


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if session == null or celebrating or overlay.visible or intro.visible or arrival.visible or offer.visible:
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
	# Reaching for the Barley Brick turns it over straight away.
	if BarleyArt.is_barley(device) and (barley_turn_at < 0.0 or _now() < barley_turn_at):
		barley_turn_at = _now()
	if _press_job(point):
		return
	# The tool rack works at every step.
	for name in RACK:
		if Reach.rect(layout["tools"][name]).has_point(point):
			if not _tool_owned(name):
				_toast("The %s is waiting in the Workshop." % _shop_name(name))
				return
			_pick_tool(name)
			return
	var step: String = session.current_step()

	# Screws: seated ones twist in place; ones in the dish are tapped to seat them first.
	if step == "rescrew":
		for id in seated.keys():
			if not session.screws_in.get(id, false) and _screw_hit(id).has_point(point):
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
	elif hit == "shell" or hit.begins_with("lift_"):
		if step == "open_shell" and session.tool != "pry":
			_slip("The lid is clipped shut. Pick up the pry tool first.")
			return
		gesture = "pry" if step == "open_shell" else "close"
		# A painted gadget's pieces come off in any order: pry the one touched.
		gesture_id = hit.trim_prefix("lift_") if hit.begins_with("lift_") else hit
	elif hit.begins_with("probe_"):
		_probe(hit.trim_prefix("probe_"))
	elif hit.begins_with("broken_"):
		gesture = "pull"
		gesture_id = hit.trim_prefix("broken_")
	elif hit.begins_with("good_") or hit == "sticker":
		_begin_drag(hit, targets, point)
		if hit.begins_with("good_"):
			session.hold_good(hit.trim_prefix("good_"))
		else:
			session.hold_sticker()
		audio.play("ui")
	elif hit == "power":
		gesture = "hold_power"
		hold_time = 0.0
	elif hit == "face":
		if step == "face_off":
			if session.tool != "suction":
				_slip("The %s is stuck on with soft glue. The suction cup lifts it." % _face_name())
				return
			gesture = "suction"
			gesture_id = hit
		else:
			_begin_drag(hit, targets, point)
	elif hit == "battery":
		if step == "battery_out":
			gesture = "lift"
			gesture_id = hit
		else:
			_begin_drag(hit, targets, point)
	elif hit == "shield":
		if step == "lift_shield":
			gesture = "lift"
			gesture_id = hit
		else:
			_begin_drag(hit, targets, point)
	elif hit.begins_with("panel_"):
		_begin_drag(hit, targets, point)
	elif hit.begins_with("ribbon_"):
		gesture = "flick" if step == "unclip_ribbons" else "latch"
		gesture_id = hit.trim_prefix("ribbon_")
	elif hit.begins_with("joint_"):
		if session.tool != "iron":
			_slip("That joint needs warming. Pick up the soldering iron.")
			return
		gesture = "solder"
		gesture_id = hit.trim_prefix("joint_")
		heat[gesture_id] = float(heat.get(gesture_id, 0.0))
	elif hit.begins_with("turn_") or hit.begins_with("seat_"):
		gesture = "seat"
		gesture_id = hit.substr(5)


func _begin_drag(hit: String, targets: Array, point: Vector2) -> void:
	for target in targets:
		if str(target["id"]) == hit:
			gesture = "drag"
			gesture_id = hit
			drag_rect = target["rect"]
			# Big pieces shrink to a hand-held size while carried.
			if hit == "shield":
				drag_rect = Rect2(point - Vector2(100, 60), Vector2(200, 120))
			grab_offset = point - drag_rect.position
			break
	audio.play("ui")


func _move(from: Vector2, to: Vector2) -> void:
	match gesture:
		"suction":
			if hold_time < HOLD_SUCTION:
				if gesture_start.distance_to(to) > 24.0:
					_end_gesture()
					_toast("Let the cup grab on for a moment, then pull.")
					boost_until = _now() + 2.5
			elif gesture_start.distance_to(to) >= PULL_DISTANCE:
				_end_gesture()
				if session.remove_face():
					_progress_made()
					var at: Vector2 = Reach.rect(layout["face"]).get_center()
					_fly("face", at, _park_center("face", at))
					_juice(at, "pop")
		"lift":
			if gesture_start.distance_to(to) >= PULL_DISTANCE:
				var id := gesture_id
				_end_gesture()
				if id == "battery" and session.remove_battery():
					_progress_made()
					var from_bat: Vector2 = Reach.rect(layout["battery"]).get_center()
					_fly("battery", from_bat, _park_center("battery", from_bat))
					_juice(from_bat, "pop")
				elif id == "shield" and session.lift_shield():
					_progress_made()
					var from_plate: Vector2 = Reach.rect(layout["shield"]).get_center()
					_fly("shield", from_plate, _park_center("shield", from_plate))
					_juice(from_plate, "pop")
		"flick":
			if gesture_start.distance_to(to) >= FLICK_DISTANCE:
				var id := gesture_id
				_end_gesture()
				if session.unclip(id):
					_progress_made()
					var from_rib: Vector2 = Reach.rect(layout["ribbons"][id]).get_center()
					_fly("piece_%s" % id, from_rib, _park_center("ribbon", from_rib, id))
					_juice(from_rib, "tick")
		"seat":
			if gesture_start.distance_to(to) > 28.0:
				_end_gesture()
		"twist":
			_twist_to(to)
		"scrub":
			_scrub(from, to)
		"pry":
			if gesture_start.distance_to(to) >= PRY_DISTANCE:
				var touched := gesture_id
				_end_gesture()
				var cover: Dictionary = MatParts.next_panel(session) if touched == "shell" else MatParts.by_id(device, touched)
				if not cover.is_empty() and session.lift_panel(str(cover.get("id", ""))):
					_progress_made()
					var cover_id := str(cover.get("id", ""))
					var spot: Vector2 = MatParts.rect_of(cover).get_center()
					_fly("piece_%s" % cover_id, _piece_origin(cover_id), spot, _piece_turn(cover_id), _piece_rest(cover_id))
					_juice(_piece_origin(cover_id), "pop")
				elif session.open_shell():
					_progress_made()
					_juice(_remove_origin(), "pop")
		"close":
			if gesture_start.distance_to(to) >= SWIPE_DISTANCE:
				_end_gesture()
				if not MatParts.next_return(session).is_empty():
					_toast("Drag each piece back from its spot.")
					boost_until = _now() + 2.5
				elif session.close_shell():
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
		"wipe":
			clean_stage.pointer_move(session, to)
			if clean_stage.take_cleaned():
				_progress_made()
				_juice(to, "wipe")
				audio.play("snap")
		"trace":
			trace_stage.pointer_move(session, to)
			if trace_stage.take_finished():
				_progress_made()
				audio.play("tick")
		"drag":
			var playfield: Rect2 = Reach.rect(layout["playfield"])
			drag_rect.position = Reach.clamp_top_left(to - grab_offset, drag_rect.size, playfield)
		"press_badge", "hold_power":
			# Sliding off the button cancels the hold.
			var area: Rect2 = Reach.rect(layout["power"]) if gesture == "hold_power" else Reach.rect(layout["slots"][session.sticker_slot()])
			if not area.grow(20).has_point(to):
				_end_gesture()


func _release() -> void:
	if gesture == "trace":
		trace_stage.lift()
	if gesture == "drag":
		var drop := drag_rect.get_center()
		var id := gesture_id
		if id == "face":
			if _near_rect(drop, Reach.rect(layout["face"]), 150.0) and session.place_face():
				_progress_made()
				_juice(Reach.rect(layout["face"]).get_center(), "snap")
			else:
				_slip("The new %s goes on the front of the case." % _face_name())
		elif id == "battery":
			if _near_rect(drop, Reach.rect(layout["battery"]), 130.0) and session.insert_battery():
				_progress_made()
				_juice(Reach.rect(layout["battery"]).get_center(), "snap")
			else:
				_slip("The battery slides into the bay on the shield.")
		elif id == "shield":
			if _near_rect(drop, Reach.rect(layout["shield"]), SHIELD_SNAP) and session.place_shield():
				_progress_made()
				_juice(Reach.rect(layout["shield"]).get_center(), "snap")
			else:
				_slip("The shield sits back over the board.")
		elif id.begins_with("panel_"):
			var panel_id := id.trim_prefix("panel_")
			if _near_rect(drop, _gadget_rect(), 110.0 if BarleyArt.is_barley(device) else 80.0) and session.return_panel(panel_id):
				_progress_made()
				if BarleyArt.is_barley(device):
					_fly("piece_%s" % panel_id, drop, _piece_origin(panel_id), 0.0, _piece_turn(panel_id))
				_juice(_piece_origin(panel_id), "snap")
			else:
				_slip("Drop it back on the gadget.")
		elif id.begins_with("good_"):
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
	elif gesture == "twist" and absf(float(twist.get(gesture_id, 0.0))) < 0.15 and pointer.distance_to(gesture_start) < 12.0 and _now() >= toast_until:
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
	elif gesture == "lift" and pointer.distance_to(gesture_start) < 12.0:
		_toast("Drag it out." if gesture_id == "battery" else "Drag the shield off to the side.")
		boost_until = _now() + 2.5
	elif gesture == "flick":
		_toast("Flick the latch: drag up from it.")
		boost_until = _now() + 2.5
	elif gesture == "latch":
		var id := gesture_id
		if Reach.rect(layout["ribbons"][id]).grow(30).has_point(pointer) and session.clip(id):
			_progress_made()
			_juice(Reach.rect(layout["ribbons"][id]).get_center(), "snap")
	elif gesture == "suction" and hold_time < HOLD_SUCTION:
		_toast("Hold the cup on the glass a moment, then pull it away.")
		boost_until = _now() + 2.5
	elif gesture == "seat" and hold_time < TAP_TIME:
		var id := gesture_id
		if session.rotate_part(id):
			flip_at[id] = _now()
			audio.play("tick")
			_progress_made()
	elif gesture == "solder" and not session.joints.get(gesture_id, false):
		_toast("Keep the iron on the joint until it glows.")
	_end_gesture()
	_refresh_hint()
	queue_redraw()


func _press_job(point: Vector2) -> bool:
	if clean_stage.blocking(session):
		_press_clean(point)
		return true
	if session.current_step() == "solder" and session.has_traces():
		_press_trace(point)
		return true
	return false


func _press_clean(point: Vector2) -> void:
	for name in ["sponge", "spray"]:
		if layout.get("tools", {}).has(name) and Reach.rect(layout["tools"][name]).has_point(point):
			_pick_tool(name)
			return
	var note := clean_stage.pointer_down(session, point)
	if note != "":
		_toast(note)
		return
	if clean_stage.take_cleaned():
		_progress_made()
		_juice(point, "wipe")
		audio.play("snap")
	if clean_stage.phase == "closeup":
		gesture = "wipe"


func _press_trace(point: Vector2) -> void:
	if TraceStage.SKIP.has_point(point):
		if session.skip_traces():
			_progress_made()
			_juice(point, "snap")
			audio.play("tick")
		return
	for name in RACK:
		if Reach.rect(layout["tools"][name]).has_point(point):
			if not _tool_owned(name):
				_toast("The %s is waiting in the Workshop." % _shop_name(name))
				return
			_pick_tool(name)
			return
	# Touching the board picks the iron up from its stand; nothing to fetch first.
	if session.tool != "iron":
		session.pick_tool("iron")
		audio.play("tick")
	var note := trace_stage.pointer_down(session, point)
	if note != "":
		_toast(note)
		return
	gesture = "trace"
	if trace_stage.take_finished():
		_progress_made()
		audio.play("tick")


func _end_gesture() -> void:
	gesture = ""
	gesture_id = ""
	has_angle = false
	hold_time = 0.0


func _tool_owned(name: String) -> bool:
	var progress := get_node_or_null("/root/Progress")
	return progress == null or progress.has_tool(name)


func _shop() -> Dictionary:
	var catalog := get_node_or_null("/root/Catalog")
	return catalog.get("shop") if catalog != null else {}


func _shop_name(id: String) -> String:
	return Workshop.tool_name(_shop(), id)


## The color of a decoration on a bench spot, or the fallback when the spot is empty.
func _decor_color(spot: String, fallback: Color) -> Color:
	var progress := get_node_or_null("/root/Progress")
	if progress == null or not progress.decor.has(spot):
		return fallback
	var entry := Workshop.item(_shop(), str(progress.decor[spot]))
	return Color.html(str(entry.get("color", fallback.to_html(false))))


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
	# Reaching for something that comes later (or earlier) gets a gentle note, never a slip.
	for other in session.steps:
		var name := str(other)
		if name == step or session._done(name):
			continue
		for r in RepairBoard.rects_for_step(device, layout, name):
			if r.has_point(point):
				_toast(_order_note(step))
				boost_until = _now() + 2.5
				return
	if _over_tray(point) and step != "swap_parts" and step != "place_sticker":
		_toast("New parts wait in the tray until the old ones are out.")


func _order_note(step: String) -> String:
	var catalog := get_node_or_null("/root/Catalog")
	if catalog != null:
		var notes: Dictionary = catalog.get("order_notes")
		if notes.has(step):
			return str(notes[step])
	return "One thing at a time. The card at the bottom says what's next."


func _begin_twist(id: String) -> void:
	var need: String = session.screw_head(id)
	if session.tool != need:
		var shape := "star-shaped" if need == "torx" else "cross-shaped"
		_slip("That screw has a %s head. It needs the %s driver." % [shape, RACK_LABELS[need]])
		return
	gesture = "twist"
	gesture_id = id
	wrong_way = 0.0
	twist[id] = float(twist.get(id, 0.0))


## Where a screw sits on screen. The 3D bench overrides this.
func _twist_center(id: String) -> Vector2:
	return _screw_hit(id).get_center()


func _screw_hit(id: String) -> Rect2:
	if BarleyArt.is_barley(device):
		return BarleyArt.screw_rect(id)
	return Reach.rect(layout["screws"][id])


func _gadget_rect() -> Rect2:
	if BarleyArt.is_barley(device):
		return BarleyArt.CONSOLE
	return Reach.rect(layout["device_body"])


## Lefty-loosey, righty-tighty: on screen, counterclockwise loosens and
## clockwise tightens. twist[id] holds progress (0 up to TWIST_NEEDED); going
## the wrong way unwinds it but never below zero, and after a little while a
## gentle note says which way to turn. Nothing is lost and it never counts as a slip.
static func twist_gain(step: String, d: float) -> float:
	# Screen y points down, so a negative angle change is counterclockwise.
	return -d if step == "unscrew" else d


func _twist_to(point: Vector2) -> void:
	var c := _twist_center(gesture_id)
	if c == Vector2.INF:
		_end_gesture()
		return
	var offset := point - c
	if offset.length() < 10.0:
		return
	var a := offset.angle()
	if has_angle:
		var gain := twist_gain(session.current_step(), wrapf(a - last_angle, -PI, PI))
		var before := float(twist[gesture_id])
		var after := clampf(before + gain, 0.0, TWIST_NEEDED)
		twist[gesture_id] = after
		if int(after / (PI * 0.5)) != int(before / (PI * 0.5)):
			audio.play("tick")
		if gain < 0.0:
			wrong_way -= gain
			if wrong_way >= WRONG_WAY_NOTE and after <= 0.0:
				_toast("Lefty-loosey: turn it the other way." if session.current_step() == "unscrew" else "Righty-tighty: turn it the other way.")
				boost_until = _now() + 2.5
				wrong_way = 0.0
	last_angle = a
	has_angle = true
	if float(twist[gesture_id]) >= TWIST_NEEDED:
		var id := gesture_id
		_end_gesture()
		twist.erase(id)
		var home := _twist_center(id)
		var dish: Vector2 = _screw_park(id)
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
	_fly("screw_%s" % id, _screw_park(id), _screw_hit(id).get_center())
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


func _finish_seat() -> void:
	var id := gesture_id
	_end_gesture()
	pressing = false
	if session.seat_part(id):
		_progress_made()
		_juice(Reach.rect(layout["slots"][session.part_slot(id)]).get_center(), "snap")
	elif session.loose.has(id):
		# Gentle: not a slip, just a nudge to turn it.
		_toast("The notch is on the other side. Tap the part to turn it first.")
		boost_until = _now() + 3.0


func _heat_joint(delta: float) -> void:
	var id := gesture_id
	var spot: Rect2 = Reach.rect(layout["joints"][id])
	if not spot.grow(26).has_point(pointer):
		return
	heat[id] = minf(1.0, float(heat.get(id, 0.0)) + delta / SOLDER_TIME)
	if int(float(heat[id]) * 6.0) != int((float(heat[id]) - delta / SOLDER_TIME) * 6.0):
		audio.play("tick")
	if float(heat[id]) >= 1.0:
		_end_gesture()
		if session.solder(id):
			heat[id] = 1.0
			_progress_made()
			_juice(spot.get_center(), "snap")


func _face_name() -> String:
	if not session.has_face():
		return "glass"
	return str(device["face"].get("name", "glass")).to_lower()


func _near_rect(point: Vector2, r: Rect2, reach: float) -> bool:
	return point.distance_to(r.get_center()) <= reach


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


func _fly(id: String, from: Vector2, to: Vector2, from_angle: float = 0.0, to_angle: float = 0.0) -> void:
	flyers[id] = {"from": from, "to": to, "start": _now(), "dur": 0.42, "a0": from_angle, "a1": to_angle}


## Where a piece sits in the gadget: its own seat on the Barley Brick, the lid otherwise.
func _piece_origin(piece_id: String) -> Vector2:
	if BarleyArt.is_barley(device):
		return BarleyArt.piece_home(piece_id)
	return _remove_origin()


func _piece_turn(piece_id: String) -> float:
	return BarleyArt.turn_of(piece_id) if BarleyArt.is_barley(device) else 0.0


func _piece_rest(piece_id: String) -> float:
	return BarleyArt.mat_angle(piece_id) if BarleyArt.is_barley(device) else 0.0


## Turns the Barley Brick over when the side it should show changes between face
## up and face down. Opening the back shell needs no turn: it just lifts away.
func _turn_barley() -> void:
	var want := BarleyArt.side_for(session, barley_turn_at >= 0.0 and _now() >= barley_turn_at)
	if want == barley_side:
		return
	if want == "face" or barley_side == "face":
		barley_flip_from = barley_side
		barley_flip_t0 = _now()
	barley_side = want


## 1 when settled; dips to 0 half way through a turn.
func _barley_squash() -> float:
	var k := (_now() - barley_flip_t0) / BarleyArt.FLIP_TIME
	if k >= 1.0 or barley_flip_from == "":
		return 1.0
	return absf(cos(k * PI))


func _barley_shown_side() -> String:
	var k := (_now() - barley_flip_t0) / BarleyArt.FLIP_TIME
	if barley_flip_from != "" and k < 0.5:
		return barley_flip_from
	return barley_side


func _draw_barley_console() -> void:
	BarleyArt.draw_console(self, session, _barley_shown_side(), _barley_squash(), flyers)
	if _barley_shown_side() == "back" and _barley_squash() >= 0.999:
		_draw_screws()


## The battery contact in the back shell's bay while the shell rests on the mat,
## with the tester's reading beside it once it has been checked.
func _draw_barley_contact() -> void:
	var shell: Dictionary = MatParts.by_id(device, "back_cover")
	if shell.is_empty() or not MatParts.parked(session, shell) or flyers.has("piece_back_cover"):
		return
	if gesture == "drag" and gesture_id == "panel_back_cover":
		return
	for part in device.get("parts", []):
		var part_id := str(part.get("id", ""))
		var slot := str(part.get("slot", ""))
		var spot: Rect2 = Reach.rect(layout["slots"][slot])
		var c := spot.get_center()
		var angle := BarleyArt.mat_angle("back_cover")
		var faulty := bool(part.get("faulty", true))
		var out: bool = session.broken_out.get(part_id, false)
		if session.installed.get(part_id, false):
			BarleyArt.draw_contact(self, c, angle, "new")
		elif not out and not flyers.has("broken_%s" % part_id):
			if gesture == "pull" and gesture_id == part_id:
				c += (pointer - gesture_start).limit_length(PULL_DISTANCE * 0.6)
			BarleyArt.draw_contact(self, c, angle, "dead" if faulty else "new")
		var reading := str(readings.get(slot, ""))
		if not reading.is_empty() and not out:
			_draw_reading(Rect2(spot.position + Vector2(0, -14), spot.size), reading)


func _remove_origin() -> Vector2:
	if BarleyArt.is_barley(device):
		return BarleyArt.CONSOLE.get_center()
	return Reach.rect(layout["shell"]).get_center()


func _park_center(role: String, fallback: Vector2, id: String = "") -> Vector2:
	var part: Dictionary = MatParts.find(device, role, id)
	if part.is_empty():
		return fallback
	return MatParts.rect_of(part).get_center()


func _screw_park(id: String) -> Vector2:
	return _park_center("screw", Reach.rect(layout["screw_dish"][id]).get_center(), id)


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
	earned_coins = 0
	if progress != null:
		earned_coins = progress.finish_repair(str(device.get("id", "")), earned_stars, _shop())
	var body: Rect2 = _gadget_rect()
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
		if StoryScene.is_walter(owner):
			story.custom_minimum_size = Vector2(240, 312)
			thanks_label.custom_minimum_size = Vector2(280, 0)
			_painted_card(overlay)
	overlay_sub.text = _result_text()
	star_row.set_meta("stars", earned_stars)
	star_row.queue_redraw()
	next_button.visible = _has_unrepaired_other()
	_celebrate_tween = create_tween()
	_celebrate_tween.tween_interval(1.4)
	_celebrate_tween.tween_callback(func() -> void:
		if visible and celebrating:
			offer.visible = true
	)


## After power-on: an optional polish step, then the thank-you card.
func _start_polish() -> void:
	offer.visible = false
	audio.play("ui")
	polish.start(device, base_layout, _shop().get("polish", {}))


func _skip_polish() -> void:
	offer.visible = false
	_show_thanks()


func _on_polished(look: Dictionary, polished: bool) -> void:
	var progress := get_node_or_null("/root/Progress")
	var id := str(device.get("id", ""))
	if polished and progress != null:
		if progress.look_for(id).is_empty():
			var bonus := int(_shop().get("coins", {}).get("polish", 0))
			progress.coins += bonus
			earned_coins += bonus
		progress.save_look(id, look)
	_show_thanks()


func _show_thanks() -> void:
	var progress := get_node_or_null("/root/Progress")
	var look: Dictionary = progress.look_for(str(device.get("id", ""))) if progress != null else {}
	story.device = DeviceArt.with_look(device, look)
	overlay_sub.text = _result_text()
	overlay.visible = true


func _build_offer() -> void:
	var parts := _card_shell()
	offer = parts[0]
	var box: VBoxContainer = parts[1]
	var title := Label.new()
	title.text = "It works! Give it a little shine?"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_override("font", Paint.bold())
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", INK)
	box.add_child(title)
	var sub := Label.new()
	sub.text = "Optional: wipe the case, pick a paint color, add stickers."
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_font_size_override("font_size", 19)
	sub.add_theme_color_override("font_color", Color("8c5a32"))
	box.add_child(sub)
	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 16)
	box.add_child(buttons)
	var skip := Button.new()
	skip.text = "Skip for now"
	skip.custom_minimum_size = Vector2(220, 72)
	skip.pressed.connect(_skip_polish)
	buttons.add_child(skip)
	var go := Button.new()
	go.text = "Polish it"
	go.custom_minimum_size = Vector2(220, 72)
	go.add_theme_stylebox_override("normal", _primary_box(Color("e07a5f")))
	go.add_theme_stylebox_override("hover", _primary_box(Color("e07a5f").lightened(0.1)))
	go.add_theme_stylebox_override("pressed", _primary_box(Color("e07a5f").darkened(0.15)))
	go.add_theme_color_override("font_color", CREAM)
	go.add_theme_color_override("font_hover_color", CREAM)
	go.pressed.connect(_start_polish)
	buttons.add_child(go)
	_painted_card(offer)


func _result_text() -> String:
	var lines: Array = []
	if earned_coins > 0:
		lines.append("+%d coins for the workshop" % earned_coins)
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
		if id != str(device.get("id", "")) and not progress.is_complete(id) and Workshop.playable(d, catalog.devices, progress.completed, progress.owned):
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
	return session.active_steps()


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
		"face_off":
			return {"verb": "LIFT", "text": "Lift off the cracked %s: hold the suction cup on it, then pull." % _face_name()}
		"open_shell":
			if BarleyArt.is_barley(device):
				if not MatParts.next_panel(session).is_empty():
					return {"verb": "LIFT", "text": "Take the pieces off, any order that's free: pry tool, then drag one away from the console."}
			return {"verb": "PRY", "text": "Pry the lid open: pry tool, then drag on the case."}
		"battery_out":
			return {"verb": "SLIDE", "text": "Battery out first: drag it out of its bay."}
		"unclip_ribbons":
			return {"verb": "FLICK", "text": "Flick each ribbon latch up to free the cables.  (%d left)" % _count_false(session.ribbons_open)}
		"lift_shield":
			return {"verb": "LIFT", "text": "Lift the metal shield off the board and set it aside."}
		"solder":
			if session.has_traces():
				return {"verb": "TRACE", "text": "Drag the iron along every line. Skip is free.  (%d left)" % _count_false(session.lines_done)}
			return {"verb": "HEAT", "text": "Hold the soldering iron on each cracked joint until it glows.  (%d left)" % _count_false(session.joints)}
		"shield_on":
			return {"verb": "DRAG", "text": "Set the shield back over the board."}
		"clip_ribbons":
			return {"verb": "PRESS", "text": "Press each ribbon latch back down.  (%d left)" % _count_false(session.ribbons_shut)}
		"battery_in":
			return {"verb": "SLIDE", "text": "Slide the battery back into its bay."}
		"face_on":
			return {"verb": "DRAG", "text": "Fit the new %s on the front." % _face_name()}
		"clean":
			return {"verb": "SCRUB", "text": "Clean one piece at a time, with the tool marked on it.  (%d left)" % _count_false(session.grime_done)}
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
				var pid := str(part.get("id", ""))
				if session.loose.has(pid):
					if int(session.loose[pid]) != 0:
						return {"verb": "TURN", "text": "Tap the %s to turn it until the notches match." % str(part.get("name", "part"))}
					return {"verb": "HOLD", "text": "Notches match. Press and hold to seat the %s." % str(part.get("name", "part"))}
			for part in device.get("parts", []):
				if not session.installed.get(str(part.get("id", "")), false):
					return {"verb": "DRAG", "text": "Fit the new %s from the tray." % str(part.get("name", "part"))}
		"place_sticker":
			if sticker_loose:
				return {"verb": "HOLD", "text": "Press and hold the badge to stick it down."}
			return {"verb": "DRAG", "text": "Set the %s on its spot." % str(device["sticker"].get("name", "badge"))}
		"close_shell":
			if BarleyArt.is_barley(device):
				if not MatParts.next_return(session).is_empty():
					return {"verb": "DRAG", "text": "Put the pieces back: drag one onto the console. Pieces underneath go in first."}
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
		_toast("You'll need the %s from the tools below." % RACK_LABELS[need])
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
		_toast("The new parts are sealed in now, so they stay put.")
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
	var idle := IDLE_BEFORE_HELP_FIRST if tutorial else IDLE_BEFORE_HELP
	return _now() < boost_until or _now() - last_progress > idle


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	if session == null or layout.is_empty():
		return
	var painted := BarleyArt.is_barley(device)
	if painted:
		BarleyArt.draw_bench(self)
	else:
		_draw_room()
	set_meta("barley_shake", shake_offset)
	draw_set_transform(shake_offset, 0.0, Vector2.ONE)
	if painted:
		_draw_barley_console()
	else:
		_draw_mat()
	_draw_rack()
	if painted:
		BarleyArt.draw_parked(self, device, session, flyers)
		_draw_barley_contact()
	else:
		_draw_organizer()
	var body: Rect2 = _gadget_rect()
	var opened: bool = session.shell_open and not session.shell_closed
	if session.powered:
		Paint.glow(self, body.get_center(), 420, Color(1.0, 0.86, 0.5, 0.35 * minf(1.0, (_now() - power_time) * 2.0)))
	if not painted:
		DeviceArt.draw(self, device, body, opened, session.powered, anim_t)
	if not opened and session.has_face():
		_draw_face_on_case()
	if gesture == "pry":
		_draw_pry_gap(body)
	if opened and not painted:
		_draw_interior()
	if not painted:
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
		elif gesture_id == "battery":
			_draw_battery(lifted.grow(-8))
		elif gesture_id == "shield":
			_draw_shield(lifted)
		elif gesture_id == "face":
			_draw_face(lifted, "new")
		elif gesture_id.begins_with("panel_"):
			var carried: Dictionary = MatParts.by_id(device, gesture_id.trim_prefix("panel_"))
			if painted:
				var carried_id := str(carried.get("id", ""))
				BarleyArt.draw_id(self, carried_id, lifted.get_center(), BarleyArt.turn_of(carried_id), BarleyArt.piece_dirty(session, carried_id), BarleyArt.board_fixed(session))
			else:
				MatParts.draw_part(self, lifted.grow(-8), carried, 1.0)
		elif painted and gesture_id.begins_with("good_"):
			BarleyArt.draw_contact(self, lifted.get_center(), 0.0, "new")
		else:
			_draw_chip(lifted.grow(-12), _drag_label(), "new")
	elif gesture == "scrub":
		_draw_cloth(pointer)
	elif pressing and gesture in ["twist", "pry", "solder", "suction"]:
		# Show the tool doing the work, held just above the fingertip.
		_draw_tool(Rect2(pointer + Vector2(-50, -96), Vector2(100, 80)), session.tool, true)
	elif gesture == "drag":
		pass
	_draw_job()
	_draw_card()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)
	if not painted:
		Paint.vignette(self, Rect2(Vector2.ZERO, size), 0.38)


func _draw_room() -> void:
	# Warm wooden desk, washed a little unevenly, with a lamp at the top left.
	Paint.round_rect(self, Rect2(Vector2.ZERO, size), 0, Color("a56b3c"), Color("6a4128"))
	Paint.wash(self, Rect2(Vector2.ZERO, size), Color(0.55, 0.32, 0.14, 0.18), 4, 7)
	for i in 10:
		var y := 70.0 + i * 72.0
		draw_line(Vector2(0, y), Vector2(size.x, y), Color(0.28, 0.15, 0.08, 0.28), 2.0)
		for k in 5:
			var x := Paint.hash01(i * 17 + k * 5) * size.x
			var w := 50.0 + Paint.hash01(i * 3 + k) * 160.0
			draw_line(Vector2(x, y + 16 + k * 10), Vector2(x + w, y + 18 + k * 10), Color(1, 0.86, 0.62, 0.07), 2.0)
	Paint.paper_grain(self, Rect2(0, 130, size.x, size.y - 130), 9, 70)
	Paint.round_rect(self, Rect2(0, 0, size.x, 128), 0, Color("3a2a22"), Color("4a382c"))
	draw_line(Vector2(0, 126), Vector2(size.x, 126), Color(INK_LINE, 0.55), 3.0)
	var lamp := _decor_color("lamp", Color(1.0, 0.78, 0.42))
	Paint.glow(self, Vector2(78, 40), 220, Color(lamp, 0.55), 14)
	Paint.glow(self, Vector2(250, 380), 520, Color(lamp.lerp(Color(1.0, 0.86, 0.6), 0.4), 0.22), 12)
	# A simple shade, not a copy of any real lamp.
	draw_line(Vector2(54, 8), Vector2(54, 36), INK_LINE, 4.0)
	var shade := PackedVector2Array([Vector2(28, 34), Vector2(80, 34), Vector2(70, 62), Vector2(38, 62)])
	draw_colored_polygon(shade, Color("f0d7a4"))
	draw_polyline(PackedVector2Array([Vector2(28, 34), Vector2(80, 34), Vector2(70, 62), Vector2(38, 62), Vector2(28, 34)]), INK_LINE, 2.0, true)


func _draw_mat() -> void:
	Paint.soft_shadow(self, MAT, 22, Vector2(0, 10), 14, 0.28)
	var mat_col := _decor_color("mat", MAT_BLUE)
	Paint.round_rect(self, MAT, 22, mat_col.lightened(0.06), mat_col.darkened(0.18))
	Paint.wash(self, MAT, Color(1, 1, 1, 0.07), 6, 6)
	Paint.wash(self, MAT, Color(0.1, 0.2, 0.16, 0.08), 15, 4)
	var inner := MAT.grow(-16)
	var step := 44.0
	var x := inner.position.x
	while x <= inner.end.x:
		draw_line(Vector2(x, inner.position.y), Vector2(x, inner.end.y), Color(1, 1, 1, 0.07), 1.0)
		x += step
	var y := inner.position.y
	while y <= inner.end.y:
		draw_line(Vector2(inner.position.x, y), Vector2(inner.end.x, y), Color(1, 1, 1, 0.07), 1.0)
		y += step
	Paint.paper_grain(self, MAT, 21, 50)
	Paint.round_outline(self, MAT, 22, INK_LINE, 3.0, 2.2)


func _draw_job() -> void:
	if session == null:
		return
	if clean_stage.wants_draw():
		clean_stage.draw(self, session, anim_t)
		if gesture == "wipe":
			_draw_tool(Rect2(pointer + Vector2(-36, -78), Vector2(120, 64)), session.tool, true)
	elif session.current_step() == "solder" and session.has_traces():
		trace_stage.draw(self, session, anim_t, gesture == "trace")
		if gesture == "trace":
			_draw_tool(Rect2(pointer + Vector2(-20, -70), Vector2(110, 56)), "iron", true)


func _draw_rack() -> void:
	# A wooden tool strip along the bottom of the screen.
	Paint.round_rect(self, RACK_PANEL, 0, Color("7a5340"), Color("5c3b28"))
	draw_line(Vector2(0, RACK_PANEL.position.y), Vector2(size.x, RACK_PANEL.position.y), INK_LINE, 3.0)
	Paint.paper_grain(self, RACK_PANEL, 4, 24)
	var names: Array = RACK
	if session != null and session.current_step() == "clean" and not session.clean_parts().is_empty():
		names = ["sponge", "spray"]
	for name in names:
		var r: Rect2 = Reach.rect(layout["tools"][name])
		var active: bool = session.tool == name
		if not _tool_owned(name):
			Paint.round_rect(self, r, 12, Color("5a3d29"), Color("4a3222"))
			Paint.round_outline(self, r, 12, Color(1, 1, 1, 0.12), 2.0)
			_draw_lock(r.get_center() + Vector2(0, -8))
			Paint.text_center(self, Rect2(r.position + Vector2(0, r.size.y - 24), Vector2(r.size.x, 20)), "Workshop", 13, Color(CREAM, 0.6), true)
			continue
		if active:
			Paint.round_rect(self, r.grow(2), 18, Color("fff6e4"), Color("f0d7a2"))
			Paint.round_outline(self, r.grow(2), 18, INK_LINE, 2.5, 1.4)
		else:
			Paint.round_rect(self, r, 18, Color("f6edd8"), Color("e7d3b4"))
			Paint.round_outline(self, r, 18, INK_LINE, 2.0, 1.4)
		_draw_tool(Rect2(r.position + Vector2(6, 4), Vector2(r.size.x - 12, r.size.y - 26)), name, active)
		Paint.text_center(self, Rect2(r.position + Vector2(0, r.size.y - 24), Vector2(r.size.x, 20)), str(RACK_LABELS[name]), 14, INK, true)


func _draw_lock(c: Vector2) -> void:
	draw_arc(c + Vector2(0, -6), 10, PI, TAU, 12, Color(CREAM, 0.6), 4.0, true)
	Paint.round_rect(self, Rect2(c + Vector2(-14, -6), Vector2(28, 22)), 5, Color(CREAM, 0.6), Color(CREAM, 0.45))


## Draws a tool lying across the given box, pointing right.
func _draw_tool(r: Rect2, name: String, lifted: bool) -> void:
	var cy := r.get_center().y
	if lifted and not (name in ["sponge", "spray"]):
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
		"iron":
			var grip := Rect2(r.position.x + 4, cy - 10, 42, 20)
			Paint.round_rect(self, grip, 9, Color("6f8f9a"), Color("4e6a74"))
			for i in 3:
				draw_line(Vector2(grip.position.x + 12 + i * 9, grip.position.y + 3), Vector2(grip.position.x + 12 + i * 9, grip.end.y - 3), Color("3b525a"), 2.0)
			draw_line(Vector2(grip.end.x, cy), Vector2(r.end.x - 10, cy), Color("cfc8be"), 4.0, true)
			var hot: bool = session != null and session.tool == "iron"
			var tip_c := Color("ffb347") if hot else Color("8e8780")
			if hot:
				Paint.glow(self, Vector2(r.end.x - 6, cy), 16, Color(1.0, 0.6, 0.2, 0.6))
			draw_colored_polygon(PackedVector2Array([Vector2(r.end.x - 12, cy - 3), Vector2(r.end.x - 2, cy), Vector2(r.end.x - 12, cy + 3)]), tip_c)
			draw_polyline(PackedVector2Array([grip.position + Vector2(0, 10), grip.position + Vector2(-4, 22), grip.position + Vector2(6, 26)]), Color("3a2e26"), 2.0, true)
		"suction":
			var cup_c := Vector2(r.end.x - 18, cy)
			draw_line(Vector2(r.position.x + 8, cy), cup_c, Color("e8d3ad"), 8.0, true)
			Paint.round_rect(self, Rect2(r.position.x + 4, cy - 9, 28, 18), 8, Color("f2cc8f"), Color("d9b06a"))
			draw_circle(cup_c, 16, Color("c0563f"))
			draw_circle(cup_c, 11, Color("e07a5f"))
			draw_circle(cup_c + Vector2(-4, -4), 4, Color(1, 1, 1, 0.35))
		"sponge":
			# A two-layer kitchen sponge: soft yellow foam on a green scrub pad.
			var h := minf(r.size.y * 0.62, 46.0)
			var pad := Rect2(r.get_center() - Vector2(h * 0.95, h * 0.5), Vector2(h * 1.9, h))
			Paint.round_rect(self, Rect2(pad.position + Vector2(0, h * 0.62), Vector2(pad.size.x, h * 0.38)), 7, Color("7fb069"), Color("5e8f50"))
			Paint.round_rect(self, Rect2(pad.position, Vector2(pad.size.x, h * 0.66)), 9, Color("f6d77c"), Color("e2bd5a"))
			for i in 6:
				var dot := pad.position + Vector2(pad.size.x * (0.15 + 0.14 * i), h * (0.2 + 0.18 * (i % 2)))
				draw_circle(dot, 2.5, Color("d9b04a"))
			Paint.round_outline(self, pad, 9, Color("8c6a2a"), 2.0)
		"spray":
			# An upright spray bottle: rounded body, label, neck, trigger head and nozzle.
			var h := minf(r.size.y * 0.92, 72.0)
			var c := r.get_center()
			var body := Rect2(c + Vector2(-h * 0.2, -h * 0.12), Vector2(h * 0.4, h * 0.6))
			Paint.round_rect(self, body, h * 0.1, Color("8fc3d9"), Color("5f97b0"))
			Paint.round_rect(self, Rect2(body.position + Vector2(h * 0.05, h * 0.14), Vector2(h * 0.3, h * 0.22)), 4, Color("f6ebd7"), Color("e7d3b0"))
			draw_rect(Rect2(c + Vector2(-h * 0.07, -h * 0.24), Vector2(h * 0.14, h * 0.13)), Color("e8ecef"))
			var head := Rect2(c + Vector2(-h * 0.14, -h * 0.4), Vector2(h * 0.42, h * 0.17))
			Paint.round_rect(self, head, 5, Color("e07a5f"), Color("b85a42"))
			draw_rect(Rect2(Vector2(head.end.x - 2, head.position.y + h * 0.04), Vector2(h * 0.08, h * 0.07)), Color("b85a42"))
			draw_polyline(PackedVector2Array([c + Vector2(-h * 0.06, -h * 0.23), c + Vector2(-h * 0.2, -h * 0.12), c + Vector2(-h * 0.16, -h * 0.02)]), Color("b85a42"), 4.0, true)
			if lifted:
				for k in 4:
					draw_circle(Vector2(head.end.x + h * (0.14 + 0.08 * k), head.get_center().y + (k - 1.5) * 5.0), 2.5, Color(0.85, 0.95, 1.0, 0.8 - 0.15 * k))
		"probe":
			var meter := Rect2(r.position.x + 4, cy - 18, 30, 36)
			Paint.round_rect(self, meter, 6, Color("f2cc8f"), Color("d9b06a"))
			draw_rect(Rect2(meter.position + Vector2(5, 6), Vector2(20, 11)), Color("2f3d4c"))
			draw_line(meter.position + Vector2(9, 12), meter.position + Vector2(20, 9), Color("9cc5a1"), 2.0)
			draw_polyline(PackedVector2Array([meter.end - Vector2(4, 10), Vector2(meter.end.x + 10, cy + 12), Vector2(meter.end.x + 18, cy)]), Color("3a2e26"), 2.0, true)
			Paint.round_rect(self, Rect2(meter.end.x + 14, cy - 5, r.end.x - meter.end.x - 30, 10), 5, Color("d9534f"), Color("b03a36"))
			draw_line(Vector2(r.end.x - 16, cy), Vector2(r.end.x - 4, cy), Color("cfc8be"), 3.0, true)


## Ghosts of every piece, then the ones that have already flown to their spots.
## Screws share one round dish. Nothing else is drawn until it leaves the gadget.
func _draw_organizer() -> void:
	var screws: Array = []
	for part in MatParts.list(device):
		if typeof(part) != TYPE_DICTIONARY:
			continue
		if str(part.get("role", "")) == "screw":
			screws.append(part)
	# The dish goes away once every screw is home again.
	var all_home := true
	for part in screws:
		all_home = all_home and MatParts.is_home(session, part)
	if not screws.is_empty() and not all_home:
		var dish := MatParts.rect_of(screws[0])
		for part in screws:
			dish = dish.merge(MatParts.rect_of(part))
		dish = dish.grow(18)
		_draw_ellipse(dish.get_center() + Vector2(0, 7), dish.size * 0.5, Color(0.12, 0.08, 0.05, 0.28))
		_draw_ellipse(dish.get_center(), dish.size * 0.5, Color("c4beb4"))
		var well := dish.grow(-12)
		_draw_ellipse(well.get_center(), well.size * 0.5, Color("8d877c"))
		_draw_ellipse_outline(dish.get_center(), dish.size * 0.5, INK_LINE, 2.5)
		# A couple of worn scratches so the dish reads as old metal.
		draw_line(dish.get_center() + Vector2(-18, -6), dish.get_center() + Vector2(10, 4), Color(1, 1, 1, 0.28), 1.5)
		draw_line(dish.get_center() + Vector2(-6, 10), dish.get_center() + Vector2(16, 14), Color(0.2, 0.14, 0.1, 0.35), 1.5)
	for part in MatParts.list(device):
		if typeof(part) != TYPE_DICTIONARY:
			continue
		var piece_id := str(part.get("id", ""))
		if gesture == "drag" and gesture_id == "panel_%s" % piece_id:
			continue
		if flyers.has("piece_%s" % piece_id) or flyers.has("screw_%s" % piece_id):
			continue
		if str(part.get("role", "")) == "screw" and MatParts.parked(session, part):
			continue
		if str(part.get("role", "")) == "face" and flyers.has("face"):
			continue
		if str(part.get("role", "")) == "battery" and flyers.has("battery"):
			continue
		if str(part.get("role", "")) == "shield" and flyers.has("shield"):
			continue
		var rect := MatParts.rect_of(part)
		if MatParts.parked(session, part):
			MatParts.draw_part(self, MatParts.fit(rect.grow(-6), part), part, 1.0, _piece_dirt(piece_id))
		elif not MatParts.is_out(session, part):
			MatParts.draw_part(self, MatParts.fit(rect.grow(-8), part), part, 0.35)


## 1 while a piece still needs cleaning, 0 once it's spotless or never dirty.
func _piece_dirt(piece_id: String) -> float:
	if session.clean_part(piece_id).is_empty():
		return 0.0
	return 0.0 if bool(session.grime_done.get(piece_id, false)) else 1.0


func _draw_ellipse(center: Vector2, radius: Vector2, color: Color) -> void:
	var pts := PackedVector2Array()
	for i in 48:
		var ang := TAU * float(i) / 48.0
		pts.append(center + Vector2(cos(ang) * radius.x, sin(ang) * radius.y))
	draw_colored_polygon(pts, color)


func _draw_ellipse_outline(center: Vector2, radius: Vector2, color: Color, width: float) -> void:
	var pts := PackedVector2Array()
	for i in 49:
		var ang := TAU * float(i) / 48.0
		pts.append(center + Vector2(cos(ang) * radius.x, sin(ang) * radius.y))
	draw_polyline(pts, color, width, true)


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
		var keyed: bool = faulty and session.is_keyed(id)
		if keyed:
			_draw_key_mark(rect)
		if faulty and session.loose.has(id):
			_draw_loose_part(rect, id, part_name)
		elif faulty and session.installed.get(id, false):
			_draw_chip(chip_rect, part_name, "new")
			if keyed:
				_draw_notch(chip_rect, 0)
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
			if keyed:
				_draw_notch(chip_rect, 0)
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
	if device.get("clean_parts", []).is_empty():
		for grime_id in device.get("grime", []):
			var key := str(grime_id)
			if session.grime_done.get(key, false):
				continue
			_draw_dust(Reach.rect(layout["grime"][key]), key.hash(), clampf(float(dirt.get(key, 1.0)), 0.15, 1.0))
	_draw_joints()
	# Layer on top of the board: shield, ribbon latches and the battery bay.
	if session.shield_covering() and not flyers.has("shield") and not (gesture == "drag" and gesture_id == "shield"):
		var plate: Rect2 = Reach.rect(layout["shield"])
		if gesture == "lift" and gesture_id == "shield":
			plate.position += (pointer - gesture_start).limit_length(PULL_DISTANCE * 0.6)
		_draw_shield(plate)
	elif session.has_shield() and session.shield_off and not session.shield_back and not flyers.has("shield") and not (gesture == "drag" and gesture_id == "shield"):
		var rested: Dictionary = MatParts.find(device, "shield")
		if rested.is_empty():
			_draw_shield(Reach.rect(layout["shield_park"]))
	_draw_ribbons()
	_draw_bay()


func _draw_key_mark(slot: Rect2) -> void:
	# A little amber marker on the socket's left end shows which way parts face.
	var c := Vector2(slot.position.x - 4, slot.get_center().y)
	draw_colored_polygon(PackedVector2Array([c + Vector2(-8, -13), c + Vector2(8, 0), c + Vector2(-8, 13)]), AMBER)


func _draw_notch(chip: Rect2, side: int) -> void:
	var x := chip.position.x + 10 if side == 0 else chip.end.x - 10
	draw_circle(Vector2(x, chip.get_center().y), 11, Color("1b2f28"))
	draw_arc(Vector2(x, chip.get_center().y), 11, 0, TAU, 20, Color(0, 0, 0, 0.35), 2.0, true)


func _draw_loose_part(slot: Rect2, id: String, part_name: String) -> void:
	var chip := slot.grow(-12)
	chip.position.y -= 8
	var flip_k := clampf((_now() - float(flip_at.get(id, -10.0))) / 0.25, 0.0, 1.0)
	var squash := absf(cos(flip_k * PI)) if flip_k < 1.0 else 1.0
	var w := chip.size.x * maxf(squash, 0.08)
	var shown := Rect2(Vector2(chip.get_center().x - w * 0.5, chip.position.y), Vector2(w, chip.size.y))
	Paint.soft_shadow(self, shown, 10, Vector2(0, 10), 6, 0.35)
	_draw_chip(shown, part_name if squash > 0.6 else "", "new")
	if squash > 0.6:
		_draw_notch(shown, int(session.loose[id]))
	if gesture == "seat" and gesture_id == id:
		draw_arc(slot.get_center(), 58, -PI * 0.5, -PI * 0.5 + TAU * clampf(hold_time / HOLD_SEAT, 0.0, 1.0), 40, AMBER, 6.0, true)


func _draw_joints() -> void:
	for joint_id in device.get("solder", []):
		var id := str(joint_id)
		var c: Vector2 = Reach.rect(layout["joints"][id]).get_center()
		var h := clampf(float(heat.get(id, 0.0)), 0.0, 1.0)
		var done: bool = session.joints.get(id, false)
		draw_line(c + Vector2(-14, -34), c + Vector2(-8, -10), Color("c9a25b"), 3.0)
		draw_line(c + Vector2(14, -34), c + Vector2(8, -10), Color("c9a25b"), 3.0)
		draw_circle(c, 26, Color("c9a25b"))
		draw_circle(c, 20, Color("8a6a3a"))
		if done:
			Paint.dome(self, c, 17, Color("d8dde0"))
			draw_circle(c + Vector2(-5, -6), 4, Color(1, 1, 1, 0.8))
			continue
		if h > 0.0:
			Paint.glow(self, c, 44 + 20 * h, Color(1.0, 0.55, 0.2, 0.75 * h))
		var blob := Color("8e8a84").lerp(Color("ffcf70"), h)
		draw_circle(c + Vector2(2, 3), 13, blob.darkened(0.2))
		draw_circle(c, 13, blob)
		if h < 0.5:
			draw_polyline(PackedVector2Array([c + Vector2(-9, -6), c + Vector2(-2, 1), c + Vector2(-5, 7), c + Vector2(6, 10)]), Color("3a2e26"), 2.0, true)
		if gesture == "solder" and gesture_id == id:
			draw_arc(c, 34, -PI * 0.5, -PI * 0.5 + TAU * h, 40, Color("ffb347"), 5.0, true)


func _draw_shield(r: Rect2) -> void:
	Paint.soft_shadow(self, r, 14, Vector2(0, 6), 8, 0.35)
	Paint.round_rect(self, r, 14, Color("dfe3e6"), Color("9aa3aa"))
	Paint.round_outline(self, r, 14, Color("6d7479"), 2.5)
	var cols := maxi(2, int(r.size.x / 34.0))
	var rows := maxi(2, int(r.size.y / 34.0))
	for i in cols:
		for k in rows:
			var p := r.position + Vector2(16 + i * (r.size.x - 32) / (cols - 1.0), 16 + k * (r.size.y - 32) / (rows - 1.0))
			draw_circle(p, 3.0, Color(0, 0, 0, 0.12))
	for i in 4:
		var y := r.position.y + r.size.y * 0.3 + i * 12
		draw_line(Vector2(r.end.x - r.size.x * 0.3, y), Vector2(r.end.x - 18, y), Color(0, 0, 0, 0.2), 4.0, true)
	var tab := Rect2(Vector2(r.end.x - 46, r.position.y - 12), Vector2(34, 18))
	Paint.round_rect(self, tab, 6, Color("cfd5d9"), Color("a3abb1"))
	draw_line(r.position + Vector2(18, 10), Vector2(r.end.x - 60, r.position.y + 10), Color(1, 1, 1, 0.5), 3.0)


func _draw_battery(r: Rect2) -> void:
	Paint.soft_shadow(self, r, 12, Vector2(0, 5), 6, 0.3)
	Paint.round_rect(self, r, 12, Color("7fb0c9"), Color("4f7f99"))
	Paint.round_outline(self, r, 12, Color("2f4f61"), 2.0)
	var band := Rect2(r.position + Vector2(8, 8), Vector2(r.size.x - 16, minf(18.0, r.size.y * 0.25)))
	Paint.round_rect(self, band, 6, Color("f6ebd7"), Color("e2d3b8"))
	draw_rect(Rect2(Vector2(r.end.x, r.get_center().y - 8), Vector2(6, 16)), Color("c9a25b"))
	var c := r.get_center() + Vector2(0, band.size.y * 0.4)
	var s := minf(r.size.y, 80.0) / 80.0
	draw_colored_polygon(PackedVector2Array([c + Vector2(4, -22) * s, c + Vector2(-10, 3) * s, c + Vector2(0, 3) * s, c + Vector2(-4, 22) * s, c + Vector2(10, -3) * s, c + Vector2(0, -3) * s]), Color("f8d77c"))


func _draw_bay() -> void:
	if not session.has_battery():
		return
	var bay: Rect2 = Reach.rect(layout["battery"])
	var present: bool = (not session.battery_out or session.battery_in) and not flyers.has("battery")
	if present:
		var r := bay
		if gesture == "lift" and gesture_id == "battery":
			r.position += (pointer - gesture_start).limit_length(PULL_DISTANCE * 0.6)
		_draw_battery(r.grow(-6))
	elif session.current_step() == "battery_in":
		Paint.dashed_round_rect(self, bay.grow(-6), 12, Color(1, 1, 1, 0.45), 2.5)


func _draw_ribbons() -> void:
	var edge: float = Reach.rect(layout["device_body"]).end.x - 30
	for ribbon_id in device.get("ribbons", []):
		var id := str(ribbon_id)
		var r: Rect2 = Reach.rect(layout["ribbons"][id])
		var y := r.get_center().y
		var unclipped: bool = session.ribbons_open[id] and not session.ribbons_shut[id]
		var tucked: bool = unclipped and not (session.has_shield() and session.shield_back)
		var ribbon_col := Color(0.93, 0.66, 0.25, 0.9)
		if tucked:
			# Unclipped cables fold aside to the case edge while the board is worked on.
			Paint.round_rect(self, Rect2(edge - 34, y - 14, 30, 28), 4, ribbon_col, ribbon_col.darkened(0.2))
			continue
		var cable := Rect2(r.get_center().x, y - 14, edge - r.get_center().x, 28)
		Paint.round_rect(self, cable, 3, ribbon_col, ribbon_col.darkened(0.15))
		for i in 5:
			draw_line(Vector2(cable.position.x, cable.position.y + 4 + i * 5), Vector2(cable.end.x, cable.position.y + 4 + i * 5), Color(0.7, 0.45, 0.15, 0.5), 1.0)
		var base := Rect2(r.position + Vector2(10, 22), Vector2(r.size.x - 20, r.size.y - 44))
		Paint.round_rect(self, base, 5, Color("3a3a3e"), Color("26262a"))
		var lift := 0.0
		if gesture == "flick" and gesture_id == id:
			lift = clampf(gesture_start.distance_to(pointer) / FLICK_DISTANCE, 0.0, 1.0)
		if unclipped:
			var bar := Rect2(Vector2(base.position.x, base.position.y - 26), Vector2(base.size.x, 14))
			Paint.round_rect(self, bar, 4, Color("6e8b74"), Color("4f6b55"))
			draw_line(Vector2(base.position.x, base.position.y), Vector2(bar.position.x, bar.end.y), Color("2f4434"), 2.0)
		else:
			var bar := Rect2(Vector2(base.position.x - 2, base.get_center().y - 9 - 18 * lift), Vector2(base.size.x + 4, 18))
			Paint.round_rect(self, bar, 4, Color("8fbf8f"), Color("5e8f66"))
			Paint.round_outline(self, bar, 4, Color("2f4434"), 2.0)


func _draw_face_on_case() -> void:
	if flyers.has("face"):
		return
	var r: Rect2 = Reach.rect(layout["face"])
	if not session.face_out:
		if gesture == "suction" and hold_time >= HOLD_SUCTION:
			r.position += (pointer - gesture_start).limit_length(PULL_DISTANCE * 0.6)
		_draw_face(r, "cracked")
		if gesture == "suction":
			var grip := clampf(hold_time / HOLD_SUCTION, 0.0, 1.0)
			draw_arc(gesture_start, 44, -PI * 0.5, -PI * 0.5 + TAU * grip, 40, AMBER, 5.0, true)
	elif session.face_in:
		_draw_face(r, "new")
	else:
		_draw_face(r, "bare")


## The gadget's front glass or button plate: cracked, bare, new, or waiting in the tray.
func _draw_face(r: Rect2, state: String) -> void:
	var style := "screen"
	if session.has_face():
		style = str(device["face"].get("style", "screen"))
	if state == "bare":
		Paint.round_rect(self, r, 16, Color(0.1, 0.07, 0.05, 0.55), Color(0.15, 0.1, 0.08, 0.55))
		for i in 4:
			var gx := r.position.x + 18 + i * (r.size.x - 36) / 3.0
			draw_line(Vector2(gx, r.position.y + 10), Vector2(gx, r.position.y + 20), Color(1, 0.95, 0.8, 0.4), 4.0, true)
		Paint.dashed_round_rect(self, r.grow(-4), 14, Color(1, 1, 1, 0.3), 2.0)
		return
	var alpha := 0.55 if state == "waiting" else 1.0
	if style == "buttons":
		var accent := Color.html(str(device.get("palette", {}).get("accent", "f2cc8f")))
		Paint.round_rect(self, r, 22, Color(accent.lightened(0.1), alpha), Color(accent.darkened(0.15), alpha))
		Paint.round_outline(self, r, 22, Color(accent.darkened(0.45), alpha), 2.5)
		var c := r.get_center()
		var offs := [Vector2(0, -0.27), Vector2(0.3, 0), Vector2(0, 0.27), Vector2(-0.3, 0)]
		var cols := [Color("e07a5f"), Color("9cc5a1"), Color("a9b8e0"), Color("f2b950")]
		for i in 4:
			var o: Vector2 = offs[i]
			var p: Vector2 = c + Vector2(o.x * r.size.x, o.y * r.size.y)
			var bc: Color = cols[i]
			if state == "cracked" and i == 1:
				bc = bc.darkened(0.45)
			Paint.dome(self, p, minf(r.size.x, r.size.y) * 0.13, Color(bc, alpha))
		if state == "cracked":
			var a := c + Vector2(r.size.x * 0.3, 0)
			draw_polyline(PackedVector2Array([a + Vector2(-14, -16), a + Vector2(-2, -2), a + Vector2(-10, 8), a + Vector2(4, 20)]), Color("2b1a16"), 3.0, true)
			draw_polyline(PackedVector2Array([r.position + Vector2(r.size.x * 0.55, 6), r.position + Vector2(r.size.x * 0.62, r.size.y * 0.3), r.position + Vector2(r.size.x * 0.58, r.size.y * 0.5)]), Color(0.17, 0.1, 0.09, 0.6), 2.0, true)
		return
	# Glass: see-through, with glare, and a web of cracks when broken.
	Paint.round_rect(self, r, 16, Color(0.82, 0.92, 0.97, 0.28 * alpha), Color(0.6, 0.75, 0.85, 0.36 * alpha))
	Paint.round_outline(self, r, 16, Color(0.9, 0.97, 1.0, 0.7 * alpha), 3.0)
	draw_line(r.position + Vector2(r.size.x * 0.15, 12), r.position + Vector2(r.size.x * 0.05, r.size.y * 0.5), Color(1, 1, 1, 0.45 * alpha), 6.0, true)
	draw_line(r.position + Vector2(r.size.x * 0.3, 12), r.position + Vector2(r.size.x * 0.2, r.size.y * 0.4), Color(1, 1, 1, 0.3 * alpha), 3.0, true)
	if state == "cracked":
		var hit := r.position + Vector2(r.size.x * 0.66, r.size.y * 0.38)
		for i in 7:
			var ang := i * TAU / 7.0 + 0.3
			var length := (0.35 + 0.6 * Paint.hash01(i * 19)) * minf(r.size.x, r.size.y) * 0.6
			var mid := hit + Vector2(cos(ang), sin(ang)) * length * 0.5 + Vector2(sin(ang * 3.0), cos(ang * 2.0)) * 6.0
			draw_polyline(PackedVector2Array([hit, mid, hit + Vector2(cos(ang), sin(ang)) * length]), Color(1, 1, 1, 0.85), 2.0, true)
		draw_arc(hit, 16, 0, TAU, 16, Color(1, 1, 1, 0.7), 2.0, true)
	elif state == "new" and session.powered:
		Paint.glow(self, r.get_center(), r.size.x * 0.4, Color(1, 1, 1, 0.12))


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


func _draw_chip(r: Rect2, label: String, state: String, label_size: int = 16) -> void:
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
	Paint.text_center(self, Rect2(r.position + Vector2(2, r.size.y * 0.5 - 2), Vector2(r.size.x - 4, r.size.y * 0.5)), label, label_size, text_color, true)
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
	# The painted console is smaller than the drawn gadgets, so its screws are too.
	var r := 14.0 if BarleyArt.is_barley(device) else 21.0
	for screw_id in device.get("screws", []):
		var key := str(screw_id)
		var head: String = session.screw_head(key)
		var home: Vector2 = Reach.rect(layout["screws"][key]).get_center()
		var dish: Vector2 = _screw_park(key)
		var flying := flyers.has("screw_%s" % key)
		var turned := float(twist.get(key, 0.0))
		var k := clampf(absf(turned) / TWIST_NEEDED, 0.0, 1.0)
		if not session.screws_out.get(key, false):
			# Turning lifts the screw toward the viewer as it backs out.
			if k > 0.0:
				draw_circle(home + Vector2(2, 4), r + 1 + 6 * k, Color(0, 0, 0, 0.15 * k))
			Paint.screw(self, home, r + 4 * k, -turned, head)
			if gesture == "twist" and gesture_id == key:
				draw_arc(home, 34, -PI * 0.5, -PI * 0.5 + TAU * k, 40, AMBER, 5.0, true)
		elif not session.screws_in.get(key, false):
			if seated.has(key):
				if not flying:
					Paint.screw(self, home, r + 4 - 4 * k, turned, head)
					if k > 0.0 or (gesture == "twist" and gesture_id == key):
						draw_arc(home, 34, -PI * 0.5, -PI * 0.5 + TAU * k, 40, AMBER, 5.0, true)
			elif not BarleyArt.is_barley(device):
				Paint.screw_hole(self, home, 12)
				if not flying:
					Paint.screw(self, dish, 19, float(key.hash() % 5), head)
		elif not flying:
			Paint.screw(self, home, r, 0.3, head)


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
		if not session.installed.get(part_id, false) and not session.loose.has(part_id):
			if gesture == "drag" and gesture_id == "good_%s" % part_id:
				Paint.dashed_round_rect(self, home.grow(-10), 12, Color(INK, 0.35), 2.0)
			elif _spares_visible():
				var ready: bool = session.broken_out.get(part_id, false)
				# The tray only says which part is spare once the fault is found.
				var label := part_name if (ready or not readings.is_empty() or session.current_step() == "done") else "Spare part"
				if BarleyArt.is_barley(device):
					# A new contact strip lying on the mat, with its name under it.
					BarleyArt.draw_contact(self, home.get_center() + Vector2(0, -8), 0.0, "new")
					Paint.text_center(self, Rect2(home.position + Vector2(-20, home.size.y - 26), Vector2(home.size.x + 40, 22)), label, 15, CREAM, true)
				else:
					# Big enough to read: the whole name fits on the chip.
					_draw_chip(home.grow(-8), label, "new" if ready else "waiting", 13)
		if session.broken_out.get(part_id, false) and not flyers.has("broken_%s" % part_id) and BarleyArt.is_barley(device):
			# The old contact lies on the mat where it was set down.
			BarleyArt.draw_contact(self, discard.get_center(), 0.35, "dead")
		elif session.broken_out.get(part_id, false) and not flyers.has("broken_%s" % part_id):
			var chip := Rect2(discard.position + Vector2(18, 32 + stacked * 18), Vector2(discard.size.x - 36, 22))
			Paint.round_rect(self, chip, 6, Color("6f5048"), Color("5a3d36"))
			draw_line(chip.position + Vector2(20, 6), chip.position + Vector2(34, 22), Color("2b1a16"), 2.0)
			stacked += 1
	if session.has_face() and session.face_out and not flyers.has("face") and MatParts.find(device, "face").is_empty():
		var shard := Rect2(discard.position + Vector2(18, 32 + stacked * 18), Vector2(discard.size.x - 36, 22))
		Paint.round_rect(self, shard, 6, Color(0.75, 0.85, 0.9, 0.8), Color(0.5, 0.6, 0.68, 0.8))
		draw_polyline(PackedVector2Array([shard.position + Vector2(30, 2), shard.position + Vector2(44, 12), shard.position + Vector2(38, 20)]), Color("2f3d4c"), 2.0)
	var face_cell: Rect2 = Reach.rect(layout["tray"]["face"])
	if session.has_face() and MatParts.find(device, "face").is_empty() and not session.face_in and not (gesture == "drag" and gesture_id == "face"):
		_draw_face(face_cell.grow(-14), "new" if session.face_out else "waiting")
	var bay_cell: Rect2 = Reach.rect(layout["tray"]["battery"])
	if session.has_battery() and MatParts.find(device, "battery").is_empty() and session.battery_out and not session.battery_in and not flyers.has("battery") and not (gesture == "drag" and gesture_id == "battery"):
		_draw_battery(bay_cell.grow(-14))
	if session.has_sticker() and not session.sticker_on and not sticker_loose and session.current_step() == "place_sticker" and not (gesture == "drag" and gesture_id == "sticker"):
		var well: Rect2 = Reach.rect(layout["tray"]["sticker"])
		_draw_badge(well.get_center() + Vector2(0, -10), 28, "")


## Spare chips stay off the mat until the fix, so take-apart is just the pieces.
func _spares_visible() -> bool:
	var step := str(session.current_step())
	return step in ["diagnose", "swap_parts", "solder", "place_sticker", "shield_on", "clip_ribbons", "battery_in", "close_shell", "rescrew", "face_on", "power_on", "done"]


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
			if BarleyArt.is_barley(device):
				BarleyArt.draw_id(self, str(id).trim_prefix("screw_"), p, k * 4.0)
			else:
				Paint.screw(self, p, 20, k * 8.0, session.screw_head(str(id).trim_prefix("screw_")))
		elif str(id) == "battery":
			_draw_battery(Rect2(p - Vector2(70, 34), Vector2(140, 68)))
		elif str(id) == "shield":
			_draw_shield(Rect2(p - Vector2(100, 70), Vector2(200, 140)))
		elif str(id) == "face":
			_draw_face(Rect2(p - Vector2(90, 60), Vector2(180, 120)), "cracked")
		elif str(id).begins_with("piece_") and BarleyArt.is_barley(device):
			var pid := str(id).trim_prefix("piece_")
			var angle := lerpf(float(f.get("a0", 0.0)), float(f.get("a1", 0.0)), e)
			BarleyArt.draw_id(self, pid, p, angle, BarleyArt.piece_dirty(session, pid), BarleyArt.board_fixed(session))
		elif str(id).begins_with("broken_") and BarleyArt.is_barley(device):
			BarleyArt.draw_contact(self, p, k * 1.2, "dead")
		elif str(id).begins_with("piece_"):
			var flying: Dictionary = MatParts.by_id(device, str(id).trim_prefix("piece_"))
			var spot := MatParts.rect_of(flying)
			var size := spot.size if spot.size.x > 8.0 else Vector2(120, 80)
			MatParts.draw_part(self, Rect2(p - size * 0.5, size), flying, 1.0, _piece_dirt(str(id).trim_prefix("piece_")))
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
			_draw_twist_guide(_screw_hit(sid).get_center())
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
	elif step == "unclip_ribbons":
		var kf := fposmod(anim_t / 1.0, 1.0)
		Paint.dashed_line(self, c, c + Vector2(0, -70), Color(glow_col, 0.85), 4.0)
		Paint.arrow_head(self, c + Vector2(0, -80), Vector2(0, -1), 18, Color(glow_col, 0.95))
		_draw_finger(c + Vector2(10, 10 - 60 * kf))
	elif target_id.begins_with("turn_"):
		_draw_twist_guide(c)
	elif _pull_dest(target_id, step) != Vector2.INF:
		var to: Vector2 = _pull_dest(target_id, step)
		var dir := (to - c).normalized()
		Paint.dashed_line(self, c, c + dir * 120, Color(glow_col, 0.85), 4.0, 12.0, 9.0, -anim_t * 40.0)
		Paint.arrow_head(self, c + dir * 130, dir, 20, Color(glow_col, 0.95))
		_draw_finger(c + dir * 60 * fposmod(anim_t / 1.2, 1.0) + Vector2(10, 10))
	elif _drop_dest(target_id, step).has_area():
		var dest: Rect2 = _drop_dest(target_id, step)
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


## Where a pulled piece goes: the broken bin, the battery cell, or the shield's rest spot.
func _pull_dest(target_id: String, step: String) -> Vector2:
	if step == "swap_parts" and target_id.begins_with("broken_"):
		return Reach.rect(layout["tray"]["discard"]).get_center()
	if step == "battery_out" and target_id == "battery":
		return Reach.rect(layout["tray"]["battery"]).get_center()
	if step == "lift_shield" and target_id == "shield":
		return Reach.rect(layout["shield_park"]).get_center()
	return Vector2.INF


## Where a carried piece is dropped.
func _drop_dest(target_id: String, step: String) -> Rect2:
	if target_id == "sticker":
		return Reach.rect(layout["slots"][session.sticker_slot()])
	if target_id.begins_with("good_"):
		return Reach.rect(layout["slots"][session.part_slot(target_id.trim_prefix("good_"))])
	if target_id == "face" and step == "face_on":
		return Reach.rect(layout["face"])
	if target_id == "battery" and step == "battery_in":
		return Reach.rect(layout["battery"])
	if target_id == "shield" and step == "shield_on":
		return Reach.rect(layout["shield"])
	return Rect2()


func _draw_ripples(c: Vector2, period: float) -> void:
	for i in 2:
		var k := fposmod(anim_t / period + i * 0.5, 1.0)
		draw_arc(c, 18.0 + k * 44.0, 0, TAU, 40, Color(1.0, 0.85, 0.45, (1.0 - k) * 0.9), 4.0, true)


## A fingertip circling the screw with a curved arrow: the twist motion.
## Counterclockwise to loosen, clockwise to tighten.
func _draw_twist_guide(c: Vector2) -> void:
	var col := Color(1.0, 0.85, 0.45, 0.9)
	var loosen: bool = session.current_step() == "unscrew"
	draw_arc(c, 40, -PI * 0.3, PI * 1.2, 32, col, 4.0, true)
	var end := -PI * 0.3 if loosen else PI * 1.2
	var tangent := Vector2(sin(end), -cos(end)) if loosen else Vector2(-sin(end), cos(end))
	Paint.arrow_head(self, c + Vector2(cos(end), sin(end)) * 40, tangent, 16, col)
	var a := anim_t * 3.0 * (-1.0 if loosen else 1.0)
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
	_draw_note()
	# Words only when they help: after a pause, a slip, a note, or Hint.
	var toasting := _now() < toast_until and not toast_text.is_empty()
	if not (toasting or _guide_on()):
		return
	var info := _instruction()
	Paint.panel(self, CARD, 18, CREAM, 1.0)
	var verb := str(info["verb"])
	var verb_colors := {
		"TWIST": Color("e07a5f"), "PRY": Color("c98a2b"), "SCRUB": Color("9a7b4f"), "TEST": Color("7b6aa8"),
		"PULL": Color("c0563f"), "DRAG": Color("5b8fb0"), "SWIPE": Color("5b8fb0"), "HOLD": MOSS, "DONE": MOSS,
		"LIFT": Color("c0563f"), "SLIDE": Color("5b8fb0"), "FLICK": Color("c98a2b"), "PRESS": MOSS,
		"HEAT": Color("d9783a"), "TURN": Color("7b6aa8"),
	}
	var vc: Color = verb_colors.get(verb, MOSS)
	var pill := Rect2(CARD.position + Vector2(12, 26), Vector2(88, 36))
	Paint.round_rect(self, pill, 18, vc.lightened(0.1), vc.darkened(0.1))
	Paint.text_center(self, pill, verb, 16, CREAM, true)
	var text := str(info["text"])
	var color := INK
	if toasting:
		text = toast_text
		color = Color("a0452f")
	Paint.text_left(self, CARD.position + Vector2(112, 50), text, 16, color, CARD.size.x - 124, true)


## The sticky note: gadget name, which part of the job you're on, and a
## counter with a little progress bar, like a jotted checklist.
func _draw_note() -> void:
	if BarleyArt.is_barley(device):
		_draw_painted_note()
		return
	var r := NOTE
	var pivot := r.get_center()
	draw_set_transform(pivot, -0.05, Vector2.ONE)
	var local := Rect2(-r.size * 0.5, r.size)
	Paint.soft_shadow(self, local, 6, Vector2(3, 8), 8, 0.3)
	Paint.round_rect(self, local, 4, Color("f4e2b4"), Color("e4c98a"))
	Paint.wash(self, local, Color(0.72, 0.5, 0.2, 0.12), 8, 3)
	Paint.paper_grain(self, local, 12, 18)
	Paint.round_outline(self, local, 4, INK_LINE, 2.2, 2.0)
	draw_line(local.position + Vector2(8, 2), local.position + Vector2(local.size.x - 8, 5), Color("e7d3a4"), 4.0)
	var phase := _phase()
	Paint.text_left(self, local.position + Vector2(16, 42), str(device.get("name", "")), 20, INK, local.size.x - 28, true)
	var counter := "%s  %d/%d" % [phase["name"], phase["done"], phase["total"]] if int(phase["total"]) > 0 else str(phase["name"])
	Paint.text_left(self, local.position + Vector2(16, 72), counter, 18, Color("6b3a28"), local.size.x - 28, true)
	draw_line(local.position + Vector2(16, 80), local.position + Vector2(16 + minf(120.0, local.size.x * 0.45), 82), INK_LINE, 1.6)
	var bar := Rect2(local.position + Vector2(16, 90), Vector2(local.size.x - 32, 12))
	Paint.round_rect(self, bar, 6, Color("e6d2a4"), Color("d8c08a"))
	var k := 1.0 if int(phase["total"]) == 0 else float(phase["done"]) / float(phase["total"])
	if k > 0.0:
		Paint.round_rect(self, Rect2(bar.position, Vector2(maxf(12.0, bar.size.x * k), bar.size.y)), 6, MOSS.lightened(0.12), MOSS)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


## The painted note keeps its own shape, up in the corner clear of Back and Hint.
func _draw_painted_note() -> void:
	# Above the top-right screw, so the note never covers a twist spot or the trace title.
	var paper := Rect2(552, 6, 156, 122)
	var pivot := paper.get_center()
	draw_set_transform(pivot, -0.04, Vector2.ONE)
	var local := Rect2(-paper.size * 0.5, paper.size)
	var note := BarleyArt.texture("ui_sticky_note.png")
	if note != null:
		draw_texture_rect(note, local, false)
	var phase := _phase()
	Paint.text_left(self, local.position + Vector2(14, 22), str(device.get("name", "")), 16, INK, local.size.x - 26, true)
	var counter := "%s  %d/%d" % [phase["name"], phase["done"], phase["total"]] if int(phase["total"]) > 0 else str(phase["name"])
	Paint.text_left(self, local.position + Vector2(14, 48), counter, 14, Color("6b3a28"), local.size.x - 26, true)
	var bar := Rect2(local.position + Vector2(14, 78), Vector2(local.size.x - 28, 10))
	Paint.round_rect(self, bar, 6, Color("e6d2a4"), Color("d8c08a"))
	var k := 1.0 if int(phase["total"]) == 0 else float(phase["done"]) / float(phase["total"])
	if k > 0.0:
		Paint.round_rect(self, Rect2(bar.position, Vector2(maxf(12.0, bar.size.x * k), bar.size.y)), 6, MOSS.lightened(0.12), MOSS)
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


const PHASES := {
	"Take apart": ["unscrew", "face_off", "open_shell", "battery_out", "unclip_ribbons", "lift_shield"],
	"Clean": ["clean"],
	"Fix": ["diagnose", "swap_parts", "solder", "place_sticker"],
	"Put back": ["shield_on", "clip_ribbons", "battery_in", "close_shell", "rescrew", "face_on"],
	"Power on": ["power_on"],
}


## Which part of the job the current step belongs to, and how many pieces of
## it are done: every screw, latch, part and dust spot counts as one.
func _phase() -> Dictionary:
	var s = session
	var step: String = s.current_step()
	var name := "All done"
	for key in PHASES.keys():
		if PHASES[key].has(step):
			name = key
	var tally := [0, 0]
	match name:
		"Take apart":
			if not MatParts.list(device).is_empty():
				for part in MatParts.list(device):
					tally[1] += 1
					if MatParts.is_out(s, part):
						tally[0] += 1
			else:
				_count(tally, s.screws_out)
				_count_one(tally, s.has_face(), s.face_out)
				_count_one(tally, true, s.shell_open)
				_count_one(tally, s.has_battery(), s.battery_out)
				_count(tally, s.ribbons_open)
				_count_one(tally, s.has_shield(), s.shield_off)
		"Clean":
			_count(tally, s.grime_done)
		"Fix":
			_count(tally, s.tested)
			_count(tally, s.broken_out)
			_count(tally, s.installed)
			if s.has_traces():
				_count(tally, s.lines_done)
			else:
				_count(tally, s.joints)
			_count_one(tally, s.has_sticker(), s.sticker_on)
		"Put back":
			if not MatParts.list(device).is_empty():
				for part in MatParts.list(device):
					tally[1] += 1
					if MatParts.is_home(s, part):
						tally[0] += 1
			else:
				_count_one(tally, s.has_shield(), s.shield_back)
				_count(tally, s.ribbons_shut)
				_count_one(tally, s.has_battery(), s.battery_in)
				_count_one(tally, true, s.shell_closed)
				_count(tally, s.screws_in)
				_count_one(tally, s.has_face(), s.face_in)
		"Power on":
			_count_one(tally, true, s.powered)
	return {"name": name, "done": tally[0], "total": tally[1]}


func _count(tally: Array, flags: Dictionary) -> void:
	for value in flags.values():
		tally[1] += 1
		if value:
			tally[0] += 1


func _count_one(tally: Array, present: bool, done: bool) -> void:
	if present:
		tally[1] += 1
		if done:
			tally[0] += 1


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
	bar.offset_top = 32
	bar.offset_right = -300
	bar.offset_bottom = 104
	bar.add_theme_constant_override("separation", 10)
	bar.mouse_filter = MOUSE_FILTER_STOP
	add_child(bar)

	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(100, 72)
	back.pressed.connect(func() -> void:
		audio.play("ui")
		exited.emit()
	)
	bar.add_child(back)

	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.mouse_filter = MOUSE_FILTER_IGNORE
	titles.add_theme_constant_override("separation", 0)
	# The sticky note shows the name and progress; these stay for reference only.
	titles.visible = false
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
	hint.custom_minimum_size = Vector2(100, 72)
	hint.pressed.connect(_on_hint_pressed)
	bar.add_child(hint)

	var reset := Button.new()
	reset.text = "Reset"
	reset.custom_minimum_size = Vector2(100, 72)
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
	style.bg_color = Color("f7f0e2")
	style.set_corner_radius_all(22)
	style.set_border_width_all(3)
	style.border_color = Color("3a2a22")
	style.shadow_color = Color(0.15, 0.08, 0.04, 0.35)
	style.shadow_size = 16
	style.shadow_offset = Vector2(0, 8)
	style.content_margin_left = 40
	style.content_margin_right = 40
	style.content_margin_top = 30
	style.content_margin_bottom = 30
	card.add_theme_stylebox_override("panel", style)
	card.draw.connect(func() -> void:
		if card.has_meta("painted"):
			return
		var paper := Rect2(Vector2.ZERO, card.size)
		Paint.paper_grain(card, paper, 5, 36)
		Paint.wash(card, paper, Color(0.72, 0.55, 0.32, 0.06), 3, 4)
	)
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
	story.custom_minimum_size = Vector2(540, 210)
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
	thanks_label.custom_minimum_size = Vector2(540, 0)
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
	again.custom_minimum_size = Vector2(250, 72)
	again.pressed.connect(func() -> void: exited.emit())
	buttons.add_child(again)
	next_button = Button.new()
	next_button.text = "Next gadget"
	next_button.custom_minimum_size = Vector2(220, 72)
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
		["1", "Pick up tools from the row at the bottom. Screws need the driver that fits their head: cross or star."],
		["2", "Use your hands: twist screws out, pry the lid, scrub dust, pull out dead parts."],
		["3", "Dead parts can look fine. Touch each one with the tester to find them."],
		["4", "The note up top keeps count. Stuck? Pause a moment, or press Hint."],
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
		text.custom_minimum_size = Vector2(480, 0)
		text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		text.add_theme_font_size_override("font_size", 19)
		text.add_theme_color_override("font_color", INK)
		line.add_child(text)
		box.add_child(line)
	var go := Button.new()
	go.text = "Let's fix it"
	go.custom_minimum_size = Vector2(260, 72)
	go.size_flags_horizontal = SIZE_SHRINK_CENTER
	go.add_theme_font_override("font", Paint.bold())
	go.pressed.connect(func() -> void:
		audio.play("ui")
		_dismiss_intro()
	)
	box.add_child(go)
	_painted_card(intro)


## The owner's note that comes with each gadget. Text comes from the device JSON.
func _build_arrival() -> void:
	var parts := _card_shell()
	arrival = parts[0]
	var box: VBoxContainer = parts[1]
	var top := VBoxContainer.new()
	top.add_theme_constant_override("separation", 14)
	box.add_child(top)
	arrival_portrait = Control.new()
	arrival_portrait.custom_minimum_size = Vector2(150, 190)
	arrival_portrait.size_flags_horizontal = SIZE_SHRINK_CENTER
	arrival_portrait.mouse_filter = MOUSE_FILTER_IGNORE
	arrival_portrait.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, arrival_portrait.size)
		var owner := StoryScene.owner_of(device)
		if StoryScene.is_walter(owner):
			BarleyArt.draw_portrait(arrival_portrait, r, false)
		else:
			Paint.round_rect(arrival_portrait, r, 20, Color("f2cc8f"), Color("e2bd87"))
			var color := Color.html(str(owner.get("color", "c9869a")))
			StoryScene.draw_person(arrival_portrait, Vector2(r.size.x * 0.5, r.size.y - 12), 1.0, color, str(owner.get("name", "")).hash(), anim_t)
	)
	top.add_child(arrival_portrait)
	var text_col := VBoxContainer.new()
	text_col.add_theme_constant_override("separation", 10)
	text_col.custom_minimum_size = Vector2(540, 0)
	top.add_child(text_col)
	arrival_title = Label.new()
	arrival_title.add_theme_font_override("font", Paint.bold())
	arrival_title.add_theme_font_size_override("font_size", 30)
	arrival_title.add_theme_color_override("font_color", INK)
	text_col.add_child(arrival_title)
	arrival_note = Label.new()
	arrival_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	arrival_note.custom_minimum_size = Vector2(540, 0)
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
	arrival_problem.custom_minimum_size = Vector2(500, 0)
	arrival_problem.add_theme_font_size_override("font_size", 19)
	arrival_problem.add_theme_color_override("font_color", Color("a0452f"))
	problem_box.add_child(arrival_problem)
	var go := Button.new()
	go.text = "Let's take a look"
	go.custom_minimum_size = Vector2(280, 72)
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


## Walter's portrait sits beside his note so the painted card stays wide.
func _row_walter(portrait: Control, text_col: Node) -> void:
	var top := portrait.get_parent()
	if top == null or text_col == null or text_col.get_parent() != top:
		return
	if top.get_child_count() > 0 and top.get_child(0) is HBoxContainer:
		return
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	top.remove_child(portrait)
	top.remove_child(text_col)
	if text_col is Control:
		text_col.custom_minimum_size = Vector2(280, 0)
		text_col.size_flags_horizontal = SIZE_EXPAND_FILL
	row.add_child(portrait)
	row.add_child(text_col)
	top.add_child(row)
	top.move_child(row, 0)


func _painted_card(root: Control) -> void:
	if root.get_child_count() < 2:
		return
	var center := root.get_child(1)
	if center.get_child_count() < 1:
		return
	var card := center.get_child(0)
	var tex := BarleyArt.texture("ui_dialogue_card.png")
	if tex == null:
		return
	var style := StyleBoxTexture.new()
	style.texture = tex
	# The leaf and the heart sit in the corners, so those stay unstretched.
	style.set_texture_margin_all(88)
	style.set_content_margin_all(20)
	card.add_theme_stylebox_override("panel", style)
	card.set_meta("painted", true)


func _fill_arrival(owner: Dictionary) -> void:
	var walter := StoryScene.is_walter(owner)
	arrival_title.visible = true
	arrival_title.text = str(owner.get("name", "Walter")) if walter else "A note from %s" % str(owner.get("name", "a friend"))
	arrival_portrait.custom_minimum_size = Vector2(220, 286) if walter else Vector2(150, 190)
	if walter:
		arrival_note.custom_minimum_size = Vector2(280, 0)
		arrival_problem.custom_minimum_size = Vector2(250, 0)
		_painted_card(arrival)
		_row_walter(arrival_portrait, arrival_title.get_parent())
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
