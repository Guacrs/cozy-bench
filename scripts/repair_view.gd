extends Control

signal exited

const Reach = preload("res://scripts/reach.gd")
const RepairSession = preload("res://scripts/repair_session.gd")
const RepairBoard = preload("res://scripts/repair_board.gd")
const DeviceArt = preload("res://scripts/device_art.gd")
const AudioFx = preload("res://scripts/audio_fx.gd")

var device: Dictionary = {}
var layout: Dictionary = {}
var session = null
var audio: Node
var particles: CPUParticles2D
var hint_label: Label
var title_label: Label
var overlay: Control
var overlay_label: Label
var dragging := false
var drag_id := ""
var drag_rect := Rect2()
var grab_offset := Vector2.ZERO
var shake_offset := Vector2.ZERO
var celebrating := false
var pulse := 0.0


func _ready() -> void:
	set_anchors_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	audio = AudioFx.new()
	add_child(audio)
	particles = CPUParticles2D.new()
	particles.one_shot = true
	particles.emitting = false
	particles.amount = 14
	particles.lifetime = 0.4
	particles.explosiveness = 0.9
	particles.spread = 70
	particles.gravity = Vector2(0, 180)
	particles.initial_velocity_min = 30
	particles.initial_velocity_max = 80
	particles.scale_amount_min = 3
	particles.scale_amount_max = 6
	particles.z_index = 4
	add_child(particles)
	_build_chrome()


func start(p_device: Dictionary, p_layout: Dictionary, p_steps: Array) -> void:
	device = p_device
	layout = p_layout
	session = RepairSession.new(p_device, p_steps)
	dragging = false
	celebrating = false
	overlay.visible = false
	title_label.text = str(device.get("name", ""))
	visible = true
	_refresh_hint()
	queue_redraw()


func _process(_delta: float) -> void:
	if not visible or session == null:
		return
	pulse = 0.5 + 0.5 * sin(float(Time.get_ticks_msec()) / 220.0)
	queue_redraw()


func _gui_input(event: InputEvent) -> void:
	if session == null or celebrating or overlay.visible:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		if event.pressed:
			_press(event.position)
		else:
			_release()
		accept_event()
	elif event is InputEventMouseMotion and dragging:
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
			hint_label.text = "That part stays in the tray until the highlighted step."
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
		elif hit == "sticker":
			session.hold_sticker()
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
		if _near_slot(drop, slot_name):
			if session.place_good(part_id, slot_name):
				_juice(drop, "snap")
		session.release_hold()
	elif id == "sticker":
		var slot_name: String = session.sticker_slot()
		if _near_slot(drop, slot_name):
			if session.place_sticker(slot_name):
				_juice(drop, "snap")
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


func _activate(target_id: String) -> void:
	var before: String = session.current_step()
	if not RepairBoard.apply(session, target_id):
		return
	if target_id == "power":
		_celebrate()
		return
	var kind := "snap"
	if before == "unscrew" or before == "rescrew":
		kind = "unscrew"
	elif before == "clean":
		kind = "wipe"
	_juice(_target_center(target_id), kind)
	_refresh_hint()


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
	particles.color = Color("f2cc8f")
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
	var progress := get_node_or_null("/root/Progress")
	if progress != null:
		progress.mark_complete(str(device.get("id", "")))
	var body: Rect2 = Reach.rect(layout["device_body"])
	particles.amount = 22
	_juice(body.get_center(), "power")
	overlay_label.text = "%s works again." % str(device.get("name", "It"))
	var tw := create_tween()
	tw.tween_interval(0.85)
	tw.tween_callback(func() -> void: overlay.visible = true)


func _refresh_hint() -> void:
	if session == null:
		return
	hint_label.text = str(session.hint().get("text", ""))


func _on_hint_pressed() -> void:
	audio.play("ui")
	_refresh_hint()
	queue_redraw()


func _on_reset_pressed() -> void:
	if session == null:
		return
	dragging = false
	drag_id = ""
	var result: String = session.reset_parts()
	audio.play("ui")
	if result == "sealed":
		hint_label.text = "The shell is closed. Parts stay seated."
	elif result == "returned":
		hint_label.text = "Loose parts are back in the tray."
	else:
		_refresh_hint()
	queue_redraw()


func _draw() -> void:
	if session == null or layout.is_empty():
		return
	draw_rect(Rect2(Vector2.ZERO, size), Color("3a2e26"))
	draw_set_transform(shake_offset, 0.0, Vector2.ONE)
	_draw_bench()
	var body: Rect2 = Reach.rect(layout["device_body"])
	var opened: bool = session.shell_open and not session.shell_closed
	DeviceArt.draw(self, device, body, opened, session.powered)
	if opened:
		_draw_interior()
	_draw_screws()
	_draw_tray_tokens()
	if dragging and (drag_id.begins_with("good_") or drag_id == "sticker"):
		_draw_token(drag_rect, _drag_label(), Color("f6ebd7"), false)
	_draw_hint_ring()
	draw_set_transform(Vector2.ZERO, 0.0, Vector2.ONE)


func _draw_bench() -> void:
	draw_circle(Vector2(520, -30), 380, Color(1.0, 0.86, 0.55, 0.16))
	_panel(Rect2(24, 96, 800, 600), Color("c4894f"), 22)
	_panel(Rect2(44, 112, 760, 36), Color("e0b072"), 10)
	_panel(Rect2(848, 96, 408, 600), Color("f6ebd7"), 22)
	var font := ThemeDB.fallback_font
	draw_string(font, Vector2(876, 136), "Parts tray", HORIZONTAL_ALIGNMENT_LEFT, 360, 22, Color("3a2e26"))


func _draw_interior() -> void:
	for slot_name in ["slot_a", "slot_b", "slot_sticker"]:
		var slot: Rect2 = Reach.rect(layout["slots"][slot_name])
		_panel(slot, Color("3a3128"), 10)
	for part in device.get("parts", []):
		var part_id := str(part.get("id", ""))
		var slot: Rect2 = Reach.rect(layout["slots"][str(part.get("slot", ""))])
		if session.installed.get(part_id, false):
			_draw_token(slot, str(part.get("name", "")), Color("f2cc8f"), false)
		elif not session.broken_out.get(part_id, false):
			_draw_token(slot, str(part.get("name", "")), Color("8c5a4a"), true)
	if session.sticker_on:
		_draw_token(Reach.rect(layout["slots"]["slot_sticker"]), str(device["sticker"].get("name", "")), Color("f6e7c1"), false)
	for grime_id in device.get("grime", []):
		var key := str(grime_id)
		if session.grime_done.get(key, false):
			continue
		var spot: Rect2 = Reach.rect(layout["grime"][key])
		draw_circle(spot.get_center(), spot.size.x * 0.34, Color(0.35, 0.26, 0.16, 0.72))


func _draw_screws() -> void:
	for screw_id in device.get("screws", []):
		var key := str(screw_id)
		var home: Rect2 = Reach.rect(layout["screws"][key])
		var dish: Rect2 = Reach.rect(layout["screw_dish"][key])
		if not session.screws_out.get(key, false):
			_draw_screw(home)
		elif not session.screws_in.get(key, false):
			# Removed screws wait in the dish, on screen, until they go back.
			_draw_screw(dish)
		elif session.shell_closed:
			_draw_screw(home)


func _draw_tray_tokens() -> void:
	var font := ThemeDB.fallback_font
	var index := 0
	var discard: Rect2 = Reach.rect(layout["tray"]["discard"])
	_panel(discard, Color("ead7b8"), 12)
	draw_string(font, discard.position + Vector2(12, 28), "Broken", HORIZONTAL_ALIGNMENT_LEFT, discard.size.x - 16, 16, Color("8c5a32"))
	var stacked := 0
	for part in device.get("parts", []):
		var part_id := str(part.get("id", ""))
		var tray_key := "part0" if index == 0 else "part1"
		var home: Rect2 = Reach.rect(layout["tray"][tray_key])
		index += 1
		if session.broken_out.get(part_id, false) and not session.installed.get(part_id, false):
			if dragging and drag_id == "good_%s" % part_id:
				continue
			_draw_token(home, str(part.get("name", "")), Color("f6ebd7"), false)
		elif session.broken_out.get(part_id, false):
			var chip := Rect2(discard.position + Vector2(16, 40 + stacked * 28), Vector2(discard.size.x - 32, 22))
			_panel(chip, Color("8c5a4a"), 6)
			stacked += 1
	if session.has_sticker() and not session.sticker_on and not (dragging and drag_id == "sticker"):
		_draw_token(Reach.rect(layout["tray"]["sticker"]), str(device["sticker"].get("name", "")), Color("fff6e0"), false)
	if str(session.current_step()) == "power_on" or session.powered:
		var power: Rect2 = Reach.rect(layout["power"])
		_panel(power, Color("6e8b74"), 16)
		draw_string(font, power.position + Vector2(0, power.size.y * 0.62), "Power", HORIZONTAL_ALIGNMENT_CENTER, power.size.x, 28, Color("f6ebd7"))


func _draw_hint_ring() -> void:
	if session.is_complete():
		return
	var target_id := str(session.hint().get("target", ""))
	var rect := Rect2()
	var found := false
	if dragging and drag_id == target_id:
		rect = drag_rect
		found = true
	else:
		for target in RepairBoard.targets_for(device, layout, session):
			if str(target["id"]) == target_id:
				rect = target["rect"]
				found = true
				break
	if not found:
		return
	var color := Color(0.9, 0.7, 0.36, 0.35 + 0.45 * pulse)
	draw_rect(rect.grow(6), color, false, 5.0)


func _draw_screw(r: Rect2) -> void:
	var c := r.get_center()
	draw_circle(c, 16, Color("e7d3b0"))
	draw_circle(c, 16, Color("8c5a32"), false, 3.0)
	draw_line(c + Vector2(-9, 0), c + Vector2(9, 0), Color("3a2e26"), 2.0, true)


func _draw_token(r: Rect2, label: String, color: Color, cracked: bool) -> void:
	_panel(r.grow(-8), color, 12)
	var font := ThemeDB.fallback_font
	var text_rect := r.grow(-16)
	draw_string(font, Vector2(text_rect.position.x, text_rect.position.y + text_rect.size.y * 0.55), label, HORIZONTAL_ALIGNMENT_CENTER, text_rect.size.x, 16, Color("3a2e26"))
	if cracked:
		draw_line(r.position + Vector2(18, 18), r.position + r.size - Vector2(18, 18), Color("6b2d2d"), 3.0, true)


func _drag_label() -> String:
	if drag_id == "sticker" and session.has_sticker():
		return str(device["sticker"].get("name", ""))
	if drag_id.begins_with("good_"):
		var part_id := drag_id.trim_prefix("good_")
		for part in device.get("parts", []):
			if str(part.get("id", "")) == part_id:
				return str(part.get("name", ""))
	return ""


func _panel(r: Rect2, color: Color, cut: float) -> void:
	DeviceArt._chunk(self, r, cut, color)


func _build_chrome() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_preset(PRESET_TOP_WIDE)
	bar.offset_left = 16
	bar.offset_top = 10
	bar.offset_right = -16
	bar.offset_bottom = 78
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
	bar.add_child(titles)
	title_label = Label.new()
	title_label.text = "Cozy Bench"
	title_label.add_theme_font_size_override("font_size", 26)
	title_label.add_theme_color_override("font_color", Color("f6ebd7"))
	titles.add_child(title_label)
	hint_label = Label.new()
	hint_label.text = "Pick a gadget."
	hint_label.add_theme_font_size_override("font_size", 16)
	hint_label.add_theme_color_override("font_color", Color("ffe1a8"))
	titles.add_child(hint_label)

	var hint := Button.new()
	hint.text = "Hint"
	hint.custom_minimum_size = Vector2(110, 56)
	hint.pressed.connect(_on_hint_pressed)
	bar.add_child(hint)

	var reset := Button.new()
	reset.text = "Reset parts"
	reset.custom_minimum_size = Vector2(160, 56)
	reset.pressed.connect(_on_reset_pressed)
	bar.add_child(reset)

	overlay = Control.new()
	overlay.set_anchors_preset(PRESET_FULL_RECT)
	overlay.visible = false
	overlay.mouse_filter = MOUSE_FILTER_STOP
	add_child(overlay)
	var dim := ColorRect.new()
	dim.set_anchors_preset(PRESET_FULL_RECT)
	dim.color = Color(0.17, 0.12, 0.08, 0.45)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	overlay.add_child(dim)
	var card := PanelContainer.new()
	card.set_anchors_preset(PRESET_CENTER)
	card.offset_left = -240
	card.offset_top = -120
	card.offset_right = 240
	card.offset_bottom = 120
	overlay.add_child(card)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	card.add_child(box)
	overlay_label = Label.new()
	overlay_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	overlay_label.add_theme_font_size_override("font_size", 28)
	box.add_child(overlay_label)
	var again := Button.new()
	again.text = "Back to the bench"
	again.custom_minimum_size = Vector2(240, 56)
	again.pressed.connect(func() -> void: exited.emit())
	box.add_child(again)
