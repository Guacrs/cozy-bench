extends Control

const ThemeFactory = preload("res://scripts/theme_factory.gd")
const RepairView = preload("res://scripts/repair_view.gd")
const Backdrop = preload("res://scripts/backdrop.gd")
const DeviceThumb = preload("res://scripts/device_thumb.gd")
const Paint = preload("res://scripts/paint.gd")

const INK := Color("3a2e26")
const CREAM := Color("f6ebd7")
const RUST := Color("8c5a32")

var backdrop: Control
var menu: Control
var select_screen: Control
var shop: Control
var repair: Control
var grid: GridContainer
var shop_status: Label
var select_progress: Label
var current_device_id := ""


func _ready() -> void:
	theme = ThemeFactory.make()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop = Backdrop.new()
	add_child(backdrop)
	_build_menu()
	_build_select()
	_build_shop()
	repair = RepairView.new()
	repair.visible = false
	repair.exited.connect(_show_select)
	repair.next_requested.connect(_open_next)
	add_child(repair)
	print("COZY_BENCH_READY devices=%d" % Catalog.devices.size())
	_show_menu()


## Android Back (and Esc on a desktop) steps back one screen; only the title screen quits.
func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		go_back()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel"):
		go_back()
		get_viewport().set_input_as_handled()


func go_back() -> void:
	if repair.visible:
		repair.go_back()
	elif select_screen.visible or shop.visible:
		_show_menu()
	else:
		Progress.save_data()
		get_tree().quit()


func _build_menu() -> void:
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(menu)
	var column := VBoxContainer.new()
	column.position = Vector2(72, 92)
	column.custom_minimum_size = Vector2(540, 0)
	column.add_theme_constant_override("separation", 14)
	menu.add_child(column)
	var title := _label("Cozy Bench", 76, CREAM, true)
	title.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.45))
	title.add_theme_constant_override("shadow_offset_y", 5)
	column.add_child(title)
	column.add_child(_label("Fix tired little gaming gadgets, one screw at a time.", 22, Color("ffd9a0")))
	column.add_child(_spacer(6))
	var how := PanelContainer.new()
	how.add_theme_stylebox_override("panel", _soft_panel(Color(0.98, 0.93, 0.85, 0.94)))
	column.add_child(how)
	var how_box := VBoxContainer.new()
	how_box.add_theme_constant_override("separation", 6)
	how.add_child(how_box)
	how_box.add_child(_label("How it works", 22, INK, true))
	for line in [
		"1.  Pick a broken gadget.",
		"2.  Grab the right tool: twist screws, pry the lid, test parts.",
		"3.  Swap the dead part, close it up, hold Power.",
	]:
		how_box.add_child(_label(line, 20, INK))
	column.add_child(_spacer(4))
	var play := _big_button("Play", Color("e07a5f"))
	play.pressed.connect(_show_select)
	column.add_child(play)
	var shop_button := _wide_button("Shop & Settings")
	shop_button.pressed.connect(_show_shop)
	column.add_child(shop_button)


func _build_select() -> void:
	select_screen = Control.new()
	select_screen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	select_screen.visible = false
	add_child(select_screen)
	var dim := ColorRect.new()
	dim.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dim.color = Color(0.1, 0.07, 0.05, 0.45)
	dim.mouse_filter = MOUSE_FILTER_IGNORE
	select_screen.add_child(dim)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 20)
	select_screen.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	column.add_child(header)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(120, 56)
	back.pressed.connect(_show_menu)
	header.add_child(back)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	header.add_child(titles)
	titles.add_child(_label("Pick a gadget to fix", 32, CREAM, true))
	select_progress = _label("", 18, Color("ffd9a0"))
	titles.add_child(select_progress)
	grid = GridContainer.new()
	grid.columns = 3
	grid.size_flags_vertical = SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	column.add_child(grid)


func _build_shop() -> void:
	shop = CenterContainer.new()
	shop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	shop.visible = false
	add_child(shop)
	var panel := PanelContainer.new()
	panel.add_theme_stylebox_override("panel", _soft_panel(CREAM))
	shop.add_child(panel)
	var column := VBoxContainer.new()
	column.custom_minimum_size = Vector2(560, 0)
	column.add_theme_constant_override("separation", 10)
	panel.add_child(column)
	var title := _label("Shop & Settings", 36, INK, true)
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(title)
	var note := _label("No ads run in this version, including during a repair. The buttons below are placeholders so Google Play Billing can be added later.", 16, RUST)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	note.custom_minimum_size = Vector2(560, 0)
	note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(note)
	for product in Billing.list_products():
		var button := _wide_button("%s — Coming soon" % str(product.get("title", "")))
		var product_id := str(product.get("id", ""))
		button.pressed.connect(func() -> void: _buy(product_id))
		column.add_child(button)
	shop_status = _label("", 18, INK)
	shop_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	column.add_child(shop_status)
	var toggles := HBoxContainer.new()
	toggles.alignment = BoxContainer.ALIGNMENT_CENTER
	toggles.add_theme_constant_override("separation", 30)
	column.add_child(toggles)
	var mute := CheckBox.new()
	mute.text = "Mute"
	mute.button_pressed = Progress.muted
	mute.toggled.connect(func(on: bool) -> void:
		Progress.muted = on
		Progress.save_data()
	)
	toggles.add_child(mute)
	var shake := CheckBox.new()
	shake.text = "Gentle screen shake"
	shake.button_pressed = Progress.shake
	shake.toggled.connect(func(on: bool) -> void:
		Progress.shake = on
		Progress.save_data()
	)
	toggles.add_child(shake)
	var tips := Button.new()
	tips.text = "Show the how-to card again"
	tips.custom_minimum_size = Vector2(0, 52)
	tips.pressed.connect(func() -> void:
		Progress.intro_seen = false
		Progress.save_data()
		shop_status.text = "The how-to card will show on your next repair."
	)
	column.add_child(tips)
	var back := _wide_button("Back")
	back.pressed.connect(_show_menu)
	column.add_child(back)


func _show_menu() -> void:
	_set_hero()
	backdrop.visible = true
	menu.visible = true
	select_screen.visible = false
	shop.visible = false
	repair.visible = false


func _show_select() -> void:
	_fill_grid()
	backdrop.hero = {}
	backdrop.queue_redraw()
	backdrop.visible = true
	menu.visible = false
	select_screen.visible = true
	shop.visible = false
	repair.visible = false


func _show_shop() -> void:
	shop_status.text = ""
	backdrop.hero = {}
	backdrop.queue_redraw()
	backdrop.visible = true
	menu.visible = false
	select_screen.visible = false
	shop.visible = true
	repair.visible = false


func _open_device(device: Dictionary) -> void:
	current_device_id = str(device.get("id", ""))
	backdrop.visible = false
	menu.visible = false
	select_screen.visible = false
	shop.visible = false
	repair.start(device, Catalog.layout, Catalog.steps)


## After a repair, jump to the next gadget that still needs fixing.
func _open_next() -> void:
	var devices: Array = Catalog.devices
	var start := 0
	for i in devices.size():
		if str(devices[i].get("id", "")) == current_device_id:
			start = i + 1
			break
	for k in devices.size():
		var device: Dictionary = devices[(start + k) % devices.size()]
		if not Progress.is_complete(str(device.get("id", ""))):
			_open_device(device)
			return
	_show_select()


func _set_hero() -> void:
	var hero: Dictionary = {}
	for device in Catalog.devices:
		if Progress.is_complete(str(device.get("id", ""))):
			hero = device
			break
	if hero.is_empty() and not Catalog.devices.is_empty():
		hero = Catalog.devices[0]
	backdrop.hero = hero
	backdrop.queue_redraw()


func _fill_grid() -> void:
	for child in grid.get_children():
		child.queue_free()
	var done := 0
	for device in Catalog.devices:
		if Progress.is_complete(str(device.get("id", ""))):
			done += 1
		grid.add_child(_device_card(device))
	if done == 0:
		select_progress.text = "Start anywhere. Each one takes a couple of minutes."
	elif done >= Catalog.devices.size():
		select_progress.text = "All %d fixed. Play any of them again." % done
	else:
		select_progress.text = "%d of %d fixed" % [done, Catalog.devices.size()]


func _device_card(device: Dictionary) -> Control:
	var button := Button.new()
	button.custom_minimum_size = Vector2(300, 280)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	button.size_flags_vertical = SIZE_EXPAND_FILL
	var device_id := str(device.get("id", ""))
	var repaired: bool = Progress.is_complete(device_id)
	button.pressed.connect(func() -> void: _open_device(device))
	var box := VBoxContainer.new()
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = 12
	box.offset_top = 12
	box.offset_right = -12
	box.offset_bottom = -10
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(box)
	var thumb := DeviceThumb.new()
	thumb.device = device
	thumb.repaired = repaired
	thumb.stars = Progress.stars_for(device_id)
	thumb.custom_minimum_size = Vector2(0, 150)
	thumb.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(thumb)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(name_row)
	var name_label := _label(str(device.get("name", "")), 24, INK, true)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_row.add_child(name_label)
	name_row.add_child(_label(_kind_label(str(device.get("kind", ""))), 16, RUST))
	var flavor := _label(str(device.get("flavor", "")), 15, Color(INK, 0.8))
	flavor.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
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


func _soft_panel(color: Color) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(24)
	style.shadow_color = Color(0, 0, 0, 0.3)
	style.shadow_size = 16
	style.shadow_offset = Vector2(0, 6)
	style.content_margin_left = 28
	style.content_margin_right = 28
	style.content_margin_top = 20
	style.content_margin_bottom = 20
	return style


func _label(text: String, font_size: int, color: Color, use_bold: bool = false) -> Label:
	var label := Label.new()
	label.text = text
	label.mouse_filter = MOUSE_FILTER_IGNORE
	if use_bold:
		label.add_theme_font_override("font", Paint.bold())
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	return label


func _wide_button(text: String) -> Button:
	var button := Button.new()
	button.text = text
	button.custom_minimum_size = Vector2(420, 62)
	return button


func _big_button(text: String, color: Color) -> Button:
	var button := _wide_button(text)
	button.custom_minimum_size = Vector2(420, 76)
	button.add_theme_font_override("font", Paint.bold())
	button.add_theme_font_size_override("font_size", 30)
	for state in ["normal", "hover", "pressed", "focus"]:
		var box := ThemeFactory.box(color.lightened(0.08 if state == "hover" else 0.0).darkened(0.15 if state == "pressed" else 0.0), 20)
		button.add_theme_stylebox_override(state, box)
	for key in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		button.add_theme_color_override(key, CREAM)
	return button


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer
