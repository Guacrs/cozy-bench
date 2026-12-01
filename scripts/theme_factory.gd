extends RefCounted

## Chunky, tactile buttons: a darker bottom edge makes them read as pressable.


static func make() -> Theme:
	var theme := Theme.new()
	var ink := Color("3a2e26")
	var cream := Color("f6ebd7")
	var moss := Color("6e8b74")
	theme.set_stylebox("normal", "Button", box(cream, 18))
	theme.set_stylebox("hover", "Button", box(Color("fff6e8"), 18))
	theme.set_stylebox("pressed", "Button", box(Color("e8d6b6"), 18, true))
	theme.set_stylebox("focus", "Button", _focus())
	theme.set_stylebox("disabled", "Button", box(Color("d9cbb4"), 18))
	theme.set_color("font_color", "Button", ink)
	theme.set_color("font_hover_color", "Button", ink)
	theme.set_color("font_pressed_color", "Button", ink)
	theme.set_color("font_focus_color", "Button", ink)
	theme.set_font_size("font_size", "Button", 22)
	theme.set_color("font_color", "Label", ink)
	theme.set_font_size("font_size", "Label", 20)
	theme.set_color("font_color", "CheckBox", ink)
	theme.set_color("font_hover_color", "CheckBox", ink)
	theme.set_color("font_pressed_color", "CheckBox", ink)
	theme.set_font_size("font_size", "CheckBox", 20)
	var flat := StyleBoxEmpty.new()
	for state in ["normal", "hover", "pressed", "focus", "hover_pressed"]:
		theme.set_stylebox(state, "CheckBox", flat)
	theme.set_color("font_color", "CheckBox", ink)
	var panel := StyleBoxFlat.new()
	panel.bg_color = cream
	panel.set_corner_radius_all(20)
	theme.set_stylebox("panel", "PanelContainer", panel)
	theme.set_color("font_hover_pressed_color", "Button", moss)
	theme.set_icon("checked", "CheckBox", _check_icon(true))
	theme.set_icon("unchecked", "CheckBox", _check_icon(false))
	theme.set_constant("h_separation", "CheckBox", 10)
	return theme


static func _check_icon(on: bool) -> ImageTexture:
	var s := 34
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(0, 0, 0, 0))
	var edge := Color("8c5a32")
	var fill := Color("6e8b74") if on else Color("fffaf0")
	for y in s:
		for x in s:
			var dx := maxf(absf(x - 16.5) - 11.0, 0.0)
			var dy := maxf(absf(y - 16.5) - 11.0, 0.0)
			var d := sqrt(dx * dx + dy * dy)
			if d <= 4.0:
				img.set_pixel(x, y, fill)
			elif d <= 6.5:
				img.set_pixel(x, y, edge if not on else Color("4f6a55"))
	if on:
		var pts := [Vector2(9, 17), Vector2(14, 23), Vector2(25, 10)]
		for seg in 2:
			var a: Vector2 = pts[seg]
			var b: Vector2 = pts[seg + 1]
			for i in 40:
				var p := a.lerp(b, i / 39.0)
				for oy in range(-2, 2):
					for ox in range(-2, 2):
						var q := Vector2i(int(p.x) + ox, int(p.y) + oy)
						if q.x >= 0 and q.y >= 0 and q.x < s and q.y < s:
							img.set_pixelv(q, Color("f6ebd7"))
	return ImageTexture.create_from_image(img)


static func box(color: Color, radius: int, pressed: bool = false) -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.bg_color = color
	b.set_corner_radius_all(radius)
	b.border_color = color.darkened(0.28)
	b.border_width_bottom = 2 if pressed else 6
	b.border_width_left = 1
	b.border_width_right = 1
	b.border_width_top = 1
	b.content_margin_left = 18
	b.content_margin_right = 18
	b.content_margin_top = 10 if not pressed else 14
	b.content_margin_bottom = 8 if not pressed else 4
	b.shadow_color = Color(0, 0, 0, 0.22)
	b.shadow_size = 4 if not pressed else 1
	b.shadow_offset = Vector2(0, 3)
	return b


static func _focus() -> StyleBoxFlat:
	var b := StyleBoxFlat.new()
	b.draw_center = false
	b.set_corner_radius_all(20)
	b.set_border_width_all(3)
	b.border_color = Color("e6b15a")
	b.expand_margin_left = 3
	b.expand_margin_right = 3
	b.expand_margin_top = 3
	b.expand_margin_bottom = 3
	return b
