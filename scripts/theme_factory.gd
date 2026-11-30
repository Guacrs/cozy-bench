extends RefCounted


static func make() -> Theme:
	var theme := Theme.new()
	var ink := Color("3a2e26")
	var cream := Color("f6ebd7")
	var hover := Color("fff6e8")
	var moss := Color("6e8b74")
	theme.set_stylebox("normal", "Button", _box(cream, 16))
	theme.set_stylebox("hover", "Button", _box(hover, 16))
	theme.set_stylebox("pressed", "Button", _box(moss, 16))
	theme.set_stylebox("focus", "Button", _box(cream, 16, Color("e6b15a")))
	theme.set_color("font_color", "Button", ink)
	theme.set_color("font_hover_color", "Button", ink)
	theme.set_color("font_pressed_color", "Button", Color("f6ebd7"))
	theme.set_color("font_focus_color", "Button", ink)
	theme.set_font_size("font_size", "Button", 22)
	theme.set_color("font_color", "Label", ink)
	theme.set_font_size("font_size", "Label", 20)
	theme.set_color("font_color", "CheckBox", ink)
	theme.set_font_size("font_size", "CheckBox", 20)
	return theme


static func _box(color: Color, radius: int, border: Color = Color(0, 0, 0, 0)) -> StyleBoxFlat:
	var box := StyleBoxFlat.new()
	box.bg_color = color
	box.corner_radius_top_left = radius
	box.corner_radius_top_right = radius
	box.corner_radius_bottom_left = radius
	box.corner_radius_bottom_right = radius
	box.content_margin_left = 16
	box.content_margin_right = 16
	box.content_margin_top = 8
	box.content_margin_bottom = 8
	if border.a > 0.0:
		box.border_color = border
		box.set_border_width_all(3)
	return box
