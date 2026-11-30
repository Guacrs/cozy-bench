extends Control

const ThemeFactory = preload("res://scripts/theme_factory.gd")
const RepairView = preload("res://scripts/repair_view.gd")
const CheckBadge = preload("res://scripts/check_badge.gd")

var menu: Control
var select_screen: Control
var shop: Control
var repair: Control
var grid: GridContainer
var shop_status: Label


func _ready() -> void:
	theme = ThemeFactory.make()
	set_anchors_preset(PRESET_FULL_RECT)
	_build_background()
	_build_menu()
	_build_select()
	_build_shop()
	repair = RepairView.new()
	repair.visible = false
	repair.exited.connect(_show_select)
	add_child(repair)
	print("COZY_BENCH_READY devices=%d" % Catalog.devices.size())
	_show_menu()


func _build_background() -> void:
	var backdrop := ColorRect.new()
	backdrop.set_anchors_preset(PRESET_FULL_RECT)
	backdrop.color = Color("3a2e26")
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(backdrop)


func _build_menu() -> void:
	var column := _panel_screen()
	menu = column.get_meta("host")
	var title := _ink_label("Cozy Bench", 56)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var sub := _ink_label("A quiet bench for tired gaming gadgets.", 20)
	sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	sub.add_theme_color_override("font_color", Color("8c5a32"))
	column.add_child(sub)
	column.add_child(_spacer(8))
	var play := _wide_button("Play")
	play.pressed.connect(_show_select)
	column.add_child(play)
	var shop_button := _wide_button("Shop & Settings")
	shop_button.pressed.connect(_show_shop)
	column.add_child(shop_button)


func _build_select() -> void:
	select_screen = Control.new()
	select_screen.set_anchors_preset(PRESET_FULL_RECT)
	select_screen.visible = false
	add_child(select_screen)
	var margin := MarginContainer.new()
	margin.set_anchors_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 20)
	margin.add_theme_constant_override("margin_bottom", 20)
	select_screen.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 12)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 12)
	column.add_child(header)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(120, 52)
	back.pressed.connect(_show_menu)
	header.add_child(back)
	var title := Label.new()
	title.text = "On the bench"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_theme_font_size_override("font_size", 32)
	title.add_theme_color_override("font_color", Color("f6ebd7"))
	header.add_child(title)
	grid = GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	column.add_child(grid)


func _build_shop() -> void:
	var column := _panel_screen()
	shop = column.get_meta("host")
	shop.visible = false
	var title := _ink_label("Shop & Settings", 36)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var note := _ink_label("No ads run in this version, including during a repair. The buttons below are placeholders so Google Play Billing can be added later.", 16)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(520, 0)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(note)
	for product in Billing.list_products():
		var button := _wide_button("%s — Coming soon" % str(product.get("title", "")))
		var product_id := str(product.get("id", ""))
		button.pressed.connect(func() -> void: _buy(product_id))
		column.add_child(button)
	shop_status = _ink_label("", 18)
	shop_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(shop_status)
	var mute := CheckBox.new()
	mute.text = "Mute"
	mute.button_pressed = Progress.muted
	mute.toggled.connect(func(on: bool) -> void:
		Progress.muted = on
		Progress.save_data()
	)
	column.add_child(mute)
	var shake := CheckBox.new()
	shake.text = "Gentle screen shake"
	shake.button_pressed = Progress.shake
	shake.toggled.connect(func(on: bool) -> void:
		Progress.shake = on
		Progress.save_data()
	)
	column.add_child(shake)
	var back := _wide_button("Back")
	back.pressed.connect(_show_menu)
	column.add_child(back)


func _show_menu() -> void:
	menu.visible = true
	select_screen.visible = false
	shop.visible = false
	repair.visible = false


func _show_select() -> void:
	_fill_grid()
	menu.visible = false
	select_screen.visible = true
	shop.visible = false
	repair.visible = false


func _show_shop() -> void:
	shop_status.text = ""
	menu.visible = false
	select_screen.visible = false
	shop.visible = true
	repair.visible = false


func _open_device(device: Dictionary) -> void:
	menu.visible = false
	select_screen.visible = false
	shop.visible = false
	repair.start(device, Catalog.layout, Catalog.steps)


func _fill_grid() -> void:
	for child in grid.get_children():
		child.queue_free()
	for device in Catalog.devices:
		grid.add_child(_device_card(device))


func _device_card(device: Dictionary) -> Control:
	var button := Button.new()
	button.custom_minimum_size = Vector2(300, 210)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.size_flags_vertical = SIZE_EXPAND_FILL
	var device_id := str(device.get("id", ""))
	button.pressed.connect(func() -> void: _open_device(device))
	var box := VBoxContainer.new()
	box.set_anchors_preset(PRESET_FULL_RECT)
	box.offset_left = 14
	box.offset_top = 12
	box.offset_right = -14
	box.offset_bottom = -12
	box.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(box)
	var row := HBoxContainer.new()
	row.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(row)
	var badge = CheckBadge.new()
	badge.on = Progress.is_complete(device_id)
	row.add_child(badge)
	var state := Label.new()
	state.mouse_filter = MOUSE_FILTER_IGNORE
	state.text = "Repaired" if badge.on else "On the bench"
	state.add_theme_color_override("font_color", Color("6e8b74") if badge.on else Color("8c5a32"))
	row.add_child(state)
	var name_label := Label.new()
	name_label.mouse_filter = MOUSE_FILTER_IGNORE
	name_label.text = str(device.get("name", ""))
	name_label.add_theme_font_size_override("font_size", 24)
	box.add_child(name_label)
	var kind := Label.new()
	kind.mouse_filter = MOUSE_FILTER_IGNORE
	kind.text = _kind_label(str(device.get("kind", "")))
	kind.add_theme_color_override("font_color", Color("8c5a32"))
	box.add_child(kind)
	var flavor := Label.new()
	flavor.mouse_filter = MOUSE_FILTER_IGNORE
	flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	flavor.text = str(device.get("flavor", ""))
	flavor.add_theme_font_size_override("font_size", 15)
	box.add_child(flavor)
	return button


func _buy(product_id: String) -> void:
	var result: Dictionary = Billing.purchase(product_id)
	shop_status.text = str(result.get("message", "Coming soon. Nothing was charged."))


func _kind_label(kind: String) -> String:
	match kind:
		"handheld":
			return "Handheld"
		"headset":
			return "Headset"
		"capture":
			return "Capture card"
		"mic":
			return "Mic"
		"stick":
			return "Arcade stick"
		"gamepad":
			return "Gamepad"
		_:
			return "Gadget"


func _panel_screen() -> VBoxContainer:
	var host := CenterContainer.new()
	host.set_anchors_preset(PRESET_FULL_RECT)
	add_child(host)
	var panel := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color("f6ebd7")
	style.set_corner_radius_all(24)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 22
	style.content_margin_bottom = 22
	panel.add_theme_stylebox_override("panel", style)
	host.add_child(panel)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(520, 0)
	column.add_theme_constant_override("separation", 12)
	column.set_meta("host", host)
	panel.add_child(column)
	return column


func _ink_label(text: String, font_size: int) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", Color("3a2e26"))
	return label


func _wide_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(420, 64)
	return button


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer
