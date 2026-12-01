extends Control

## The optional polish step after a repair: wipe fingerprints off the case,
## pick a paint color, and press on a few stickers. Then a before/after card.
## Nothing here can block finishing: Done, Skip and Back all move on at once.

signal finished(look: Dictionary, polished: bool)

const Paint = preload("res://scripts/paint.gd")
const DeviceArt = preload("res://scripts/device_art.gd")
const Reach = preload("res://scripts/reach.gd")
const AudioFx = preload("res://scripts/audio_fx.gd")

const INK := Color("3a2e26")
const CREAM := Color("f6ebd7")
const MOSS := Color("6e8b74")
const PANEL := Rect2(16, 640, 688, 420)
const SWATCH := 80.0
const SMUDGE_SPOTS := [Vector2(0.2, 0.28), Vector2(0.74, 0.24), Vector2(0.3, 0.74), Vector2(0.8, 0.7)]
const SCRUB_PER_PIXEL := 1.0 / 220.0

var device: Dictionary = {}
var body := Rect2(110, 200, 500, 380)
var paints: Array = []
var shapes: Array = []
var max_stickers := 4
var paint := ""
var stickers: Array = []
var smudges: Array = []
var t := 0.0
var pressing := false
var mode := ""
var held_shape := ""
var pointer := Vector2.ZERO
var showing_card := false
var audio: Node
var card: Control
var before_art: Control
var after_art: Control
var card_title: Label
var done_button: Button
var skip_button: Button


func _ready() -> void:
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_STOP
	visible = false
	audio = AudioFx.new()
	add_child(audio)
	_build_bar()
	_build_card()


func start(p_device: Dictionary, layout: Dictionary, polish: Dictionary) -> void:
	device = p_device
	if layout.has("device_body"):
		body = Reach.rect(layout["device_body"])
	paints = polish.get("paints", ["e07a5f"])
	shapes = polish.get("stickers", ["star"])
	max_stickers = int(polish.get("max_stickers", 4))
	paint = ""
	stickers = []
	smudges = []
	for i in SMUDGE_SPOTS.size():
		smudges.append(1.0)
	mode = ""
	held_shape = ""
	pressing = false
	showing_card = false
	card.visible = false
	visible = true
	queue_redraw()


func look() -> Dictionary:
	var out := {"stickers": stickers.duplicate(true)}
	if not paint.is_empty():
		out["paint"] = paint
	return out


func touched() -> bool:
	return not paint.is_empty() or not stickers.is_empty() or clean_amount() > 0.0


func clean_amount() -> float:
	var total := 0.0
	for s in smudges:
		total += 1.0 - float(s)
	return total / maxf(1.0, smudges.size())


## Done: show the before/after card. Pressed again (or Back), carry on.
func finish() -> void:
	if not visible:
		return
	if showing_card or not touched():
		_close(touched())
		return
	showing_card = true
	card_title.text = "Before and after"
	before_art.queue_redraw()
	after_art.queue_redraw()
	card.visible = true
	audio.play("power")


func skip() -> void:
	_close(false)


func go_back() -> void:
	if showing_card:
		_close(touched())
	else:
		finish()


func _close(polished: bool) -> void:
	visible = false
	card.visible = false
	showing_card = false
	finished.emit(look() if polished else {}, polished)


func _process(delta: float) -> void:
	if visible:
		t += delta
		queue_redraw()
		if card.visible:
			after_art.queue_redraw()


# ---------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
	if showing_card:
		return
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		pointer = event.position
		if event.pressed:
			pressing = true
			_press(event.position)
		else:
			pressing = false
			_release(event.position)
		accept_event()
	elif event is InputEventMouseMotion and pressing:
		var from := pointer
		pointer = event.position
		if mode == "wipe":
			_wipe(from, pointer)
		accept_event()


func _press(point: Vector2) -> void:
	mode = ""
	for i in paints.size():
		if _swatch_rect(i).has_point(point):
			paint = str(paints[i]) if paint != str(paints[i]) else ""
			audio.play("pop")
			return
	if _swatch_rect(paints.size()).has_point(point):
		paint = ""
		audio.play("tick")
		return
	for i in shapes.size():
		if _sticker_rect(i).has_point(point):
			mode = "sticker"
			held_shape = str(shapes[i])
			audio.play("ui")
			return
	if body.has_point(point):
		# Tapping a placed sticker peels it off again.
		for i in range(stickers.size() - 1, -1, -1):
			if _sticker_pos(stickers[i]).distance_to(point) < 36.0:
				stickers.remove_at(i)
				audio.play("tick")
				return
		mode = "wipe"
		_wipe(point, point)


func _release(point: Vector2) -> void:
	if mode == "sticker" and body.grow(-10).has_point(point):
		if stickers.size() >= max_stickers:
			stickers.remove_at(0)
		stickers.append({"shape": held_shape, "x": snappedf((point.x - body.position.x) / body.size.x, 0.001), "y": snappedf((point.y - body.position.y) / body.size.y, 0.001)})
		audio.play("snap")
	mode = ""
	held_shape = ""


func _wipe(from: Vector2, to: Vector2) -> void:
	var moved := maxf(from.distance_to(to), 6.0)
	for i in smudges.size():
		if float(smudges[i]) <= 0.0:
			continue
		if _smudge_center(i).distance_to(to) < 70.0:
			smudges[i] = maxf(0.0, float(smudges[i]) - moved * SCRUB_PER_PIXEL)
			if float(smudges[i]) <= 0.0:
				audio.play("wipe")


func _smudge_center(i: int) -> Vector2:
	var k: Vector2 = SMUDGE_SPOTS[i]
	return body.position + Vector2(k.x * body.size.x, k.y * body.size.y)


func _sticker_pos(sticker: Dictionary) -> Vector2:
	return body.position + Vector2(float(sticker["x"]) * body.size.x, float(sticker["y"]) * body.size.y)


## Paint swatches sit in rows of six; the last cell is "original color".
func _swatch_rect(i: int) -> Rect2:
	return Rect2(PANEL.position + Vector2(22 + (i % 6) * (SWATCH + 30), 62 + int(i / 6) * (SWATCH + 12)), Vector2(SWATCH, SWATCH))


func _sticker_rect(i: int) -> Rect2:
	return Rect2(PANEL.position + Vector2(22 + (i % 6) * (SWATCH + 30), 300 + int(i / 6) * (SWATCH + 12)), Vector2(SWATCH, SWATCH))


# ---------------------------------------------------------------- drawing

func _draw() -> void:
	Paint.round_rect(self, Rect2(Vector2.ZERO, size), 0, Color("8a5a36"), Color("6a4128"))
	Paint.round_rect(self, Rect2(0, 0, size.x, 128), 0, Color("2b211b"), Color("3b2d23"))
	Paint.glow(self, body.get_center(), 520, Color(1.0, 0.85, 0.55, 0.3), 12)
	var mat := Rect2(16, 136, 688, 496)
	Paint.round_rect(self, mat, 18, Color("3f78a6"), Color("2f5f86"))
	var shown := DeviceArt.with_look(device, look())
	DeviceArt.draw(self, shown, body, false, true, t)
	var heads: Dictionary = device.get("screw_heads", {})
	for id in device.get("screws", []):
		if DeviceArt.SCREW_SPOTS.has(str(id)):
			Paint.screw(self, body.position + DeviceArt.SCREW_SPOTS[str(id)], 21, 0.3, str(heads.get(str(id), device.get("screw_head", "phillips"))))
	for i in smudges.size():
		var amount := float(smudges[i])
		if amount <= 0.0:
			var sparkle := 0.5 + 0.5 * sin(t * 5.0 + i)
			draw_colored_polygon(Paint.star_points(_smudge_center(i) + Vector2(20, -20), 8 + 4 * sparkle, 2, 4), Color(1, 1, 1, 0.5 * sparkle))
			continue
		_draw_smudge(_smudge_center(i), i, amount)
	if mode == "wipe" and pressing:
		var cloth := Rect2(pointer - Vector2(34, 26), Vector2(68, 52))
		Paint.round_rect(self, cloth, 14, Color("9cc5d9"), Color("7aa7bf"))
	Paint.text_left(self, Vector2(28, 1100), "Wipe the case, pick a paint, press on stickers.", 17, CREAM, -1, true)
	Paint.text_left(self, Vector2(28, 1128), "Tap a sticker to peel it off.", 17, CREAM, -1, true)
	_draw_panel()
	if mode == "sticker" and pressing:
		DeviceArt.draw_sticker(self, pointer + Vector2(0, -30), held_shape, 40.0)


func _draw_smudge(c: Vector2, seed_value: int, amount: float) -> void:
	for k in 5:
		var off := Vector2(Paint.hash01(seed_value * 13 + k) - 0.5, Paint.hash01(seed_value * 7 + k * 3) - 0.5) * 60.0
		draw_circle(c + off, 18 + 6 * Paint.hash01(k + seed_value), Color(0.35, 0.28, 0.2, 0.28 * amount))
	for ring in 4:
		draw_arc(c + Vector2(8, 4), 8 + ring * 6, 0.3, PI * 1.7, 14, Color(0.3, 0.24, 0.18, 0.35 * amount), 2.0, true)


func _draw_panel() -> void:
	Paint.round_rect(self, PANEL, 18, Color("e2bd87"), Color("c99d65"))
	Paint.round_outline(self, PANEL, 18, Color("8c5a32"), 3.0)
	Paint.text_left(self, PANEL.position + Vector2(22, 44), "Paint", 22, INK, -1, true)
	for i in paints.size() + 1:
		var r := _swatch_rect(i)
		var original := i == paints.size()
		var col := Color.html(str(device.get("palette", {}).get("body", "c4894f"))) if original else Color.html(str(paints[i]))
		var picked := (paint.is_empty() and original) or (not original and paint == str(paints[i]))
		Paint.round_rect(self, r, 16, col.lightened(0.1), col.darkened(0.12))
		Paint.round_outline(self, r, 16, Color("a0452f") if picked else col.darkened(0.4), 4.0 if picked else 2.0)
		if original:
			Paint.text_center(self, Rect2(r.position + Vector2(0, r.size.y - 26), Vector2(r.size.x, 20)), "Original", 13, CREAM, true)
	Paint.text_left(self, PANEL.position + Vector2(22, 286), "Stickers  (%d of %d)" % [stickers.size(), max_stickers], 22, INK, -1, true)
	for i in shapes.size():
		var r := _sticker_rect(i)
		Paint.round_rect(self, r, 16, Color("f6ebd7"), Color("e8d3ad"))
		DeviceArt.draw_sticker(self, r.get_center(), str(shapes[i]), 40.0)


# ---------------------------------------------------------------- buttons and the before/after card

func _build_bar() -> void:
	var bar := HBoxContainer.new()
	bar.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	bar.offset_left = 16
	bar.offset_top = 32
	bar.offset_right = -16
	bar.offset_bottom = 104
	bar.add_theme_constant_override("separation", 12)
	add_child(bar)
	var title := Label.new()
	title.text = "Make it shine"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_theme_font_override("font", Paint.bold())
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", CREAM)
	bar.add_child(title)
	skip_button = Button.new()
	skip_button.text = "Skip"
	skip_button.custom_minimum_size = Vector2(140, 72)
	skip_button.pressed.connect(skip)
	bar.add_child(skip_button)
	done_button = Button.new()
	done_button.text = "Done"
	done_button.custom_minimum_size = Vector2(180, 72)
	done_button.add_theme_stylebox_override("normal", _box(MOSS))
	done_button.add_theme_stylebox_override("hover", _box(MOSS.lightened(0.1)))
	done_button.add_theme_stylebox_override("pressed", _box(MOSS.darkened(0.15)))
	done_button.add_theme_color_override("font_color", CREAM)
	done_button.add_theme_color_override("font_hover_color", CREAM)
	done_button.pressed.connect(finish)
	bar.add_child(done_button)


func _build_card() -> void:
	card = Control.new()
	card.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	card.visible = false
	card.mouse_filter = MOUSE_FILTER_STOP
	add_child(card)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.color = Color(0.12, 0.08, 0.05, 0.6)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.mouse_filter = MOUSE_FILTER_IGNORE
	card.add_child(center)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = CREAM
	style.set_corner_radius_all(26)
	style.set_border_width_all(3)
	style.border_color = Color("c99d65")
	style.content_margin_left = 36
	style.content_margin_right = 36
	style.content_margin_top = 26
	style.content_margin_bottom = 26
	panel.add_theme_stylebox_override("panel", style)
	center.add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	panel.add_child(box)
	card_title = Label.new()
	card_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	card_title.add_theme_font_override("font", Paint.bold())
	card_title.add_theme_font_size_override("font_size", 32)
	card_title.add_theme_color_override("font_color", INK)
	box.add_child(card_title)
	# Portrait: before above after.
	var row := VBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	box.add_child(row)
	before_art = _art_panel(row, "Before", false)
	after_art = _art_panel(row, "After", true)
	var go := Button.new()
	go.text = "Lovely! Carry on"
	go.custom_minimum_size = Vector2(300, 72)
	go.size_flags_horizontal = SIZE_SHRINK_CENTER
	go.add_theme_stylebox_override("normal", _box(MOSS))
	go.add_theme_stylebox_override("hover", _box(MOSS.lightened(0.1)))
	go.add_theme_stylebox_override("pressed", _box(MOSS.darkened(0.15)))
	go.add_theme_color_override("font_color", CREAM)
	go.add_theme_color_override("font_hover_color", CREAM)
	go.pressed.connect(func() -> void: _close(true))
	box.add_child(go)


func _art_panel(row: BoxContainer, caption: String, after: bool) -> Control:
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	row.add_child(col)
	var art := Control.new()
	art.custom_minimum_size = Vector2(420, 230)
	art.mouse_filter = MOUSE_FILTER_IGNORE
	art.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, art.size)
		Paint.round_rect(art, r, 18, Color("467563") if after else Color("6b6359"), Color("355c4d") if after else Color("4f4943"))
		if after:
			Paint.glow(art, r.get_center(), 200, Color(1, 0.9, 0.6, 0.3))
			DeviceArt.draw_thumb(art, DeviceArt.with_look(device, look()), r.grow(-10), true, t)
			for i in 4:
				var p := r.position + Vector2(40 + i * 90, 40 + 20 * sin(t * 2.0 + i))
				art.draw_colored_polygon(Paint.star_points(p, 8 + 3 * sin(t * 4.0 + i), 2, 4), Color(1, 1, 1, 0.7))
		else:
			DeviceArt.draw_thumb(art, device, r.grow(-10), false, 0.0)
			for i in 6:
				var p := r.position + Vector2(70 + Paint.hash01(i * 5) * 220, 60 + Paint.hash01(i * 9) * 140)
				art.draw_circle(p, 16 + 10 * Paint.hash01(i), Color(0.35, 0.28, 0.2, 0.35))
	)
	col.add_child(art)
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_override("font", Paint.bold())
	label.add_theme_font_size_override("font_size", 20)
	label.add_theme_color_override("font_color", Color("8c5a32"))
	col.add_child(label)
	return art


func _box(color: Color) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.set_corner_radius_all(18)
	box.border_width_bottom = 5
	box.border_color = color.darkened(0.3)
	box.content_margin_left = 18
	box.content_margin_right = 18
	return box
