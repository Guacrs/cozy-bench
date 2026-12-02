extends Control

const ThemeFactory = preload("res://scripts/theme_factory.gd")
const RepairView = preload("res://scripts/repair_view.gd")
const RepairView3D = preload("res://scripts/repair_view_3d.gd")
const Bench3D = preload("res://scripts/bench3d.gd")
const Backdrop = preload("res://scripts/backdrop.gd")
const DeviceThumb = preload("res://scripts/device_thumb.gd")
const Paint = preload("res://scripts/paint.gd")
const Workshop = preload("res://scripts/workshop.gd")
const BenchDecor = preload("res://scripts/bench_decor.gd")
const BarleyArt = preload("res://scripts/barley_art.gd")
const CaptureRun = preload("res://scripts/capture_run.gd")

const INK := Color("3a2e26")
const CREAM := Color("f6ebd7")
const RUST := Color("8c5a32")
const MOSS := Color("6e8b74")

var backdrop: Control
var menu: Control
var select_screen: Control
var shop: Control
var workshop: Control
## The bench in use: the flat one, or the 3D one for gadgets with a model.
var repair: Control
var repair_flat: Control
var repair_3d: Control
var cards_row: VBoxContainer
var day_tabs: HFlowContainer
var shop_status: Label
var select_title: Label
var select_progress: Label
var select_status: Label
var workshop_status: Label
var tools_box: VBoxContainer
var decor_grid: GridContainer
var coin_labels: Array = []
var current_device_id := ""
var current_day := 1
var capture_run = null


func _ready() -> void:
	theme = ThemeFactory.make()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	backdrop = Backdrop.new()
	add_child(backdrop)
	_build_menu()
	_build_select()
	_build_shop()
	_build_workshop()
	repair_flat = RepairView.new()
	repair_3d = RepairView3D.new()
	for view in [repair_flat, repair_3d]:
		view.visible = false
		view.exited.connect(_show_select)
		view.next_requested.connect(_open_next)
		add_child(view)
	repair = repair_flat
	var bench := BarleyArt.texture("bench_bg.png")
	print("COZY_BENCH_ART %d" % (0 if bench == null else bench.get_width()))
	print("COZY_BENCH_USER %s" % OS.get_user_data_dir())
	_emulator_framebuffer()
	print("COZY_BENCH_READY devices=%d" % Catalog.devices.size())
	_show_menu()
	capture_run = CaptureRun.new()
	if capture_run.armed():
		capture_run.attach(self)
		print("CAPTURE_ARMED")


func _process(_delta: float) -> void:
	if capture_run != null and capture_run.active:
		capture_run.tick()


## The CI emulator's SwiftShader claims GLES3 but drops RGB10_A2 frames, so
## adb screencap shows only the clear color. A transparent viewport uses RGBA8,
## which that emulator actually presents. Phones keep the normal framebuffer.
func _emulator_framebuffer() -> void:
	var info := RenderingServer.get_video_adapter_name()
	var driver := OS.get_video_adapter_driver_info()
	for part in driver:
		info += " " + str(part)
	print("COZY_BENCH_GL %s" % info)
	if info.findn("swiftshader") >= 0 or info.findn("llvmpipe") >= 0:
		get_viewport().transparent_bg = true
		print("COZY_BENCH_FB rgba8")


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
	elif select_screen.visible or shop.visible or workshop.visible:
		_show_menu()
	else:
		Progress.save_data()
		get_tree().quit()


# ---------------------------------------------------------------- title

func _build_menu() -> void:
	menu = Control.new()
	menu.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(menu)
	var column := VBoxContainer.new()
	column.position = Vector2(40, 48)
	column.custom_minimum_size = Vector2(640, 0)
	column.add_theme_constant_override("separation", 16)
	menu.add_child(column)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", BarleyArt.paper_style(28))
	column.add_child(card)
	var how_box := VBoxContainer.new()
	how_box.add_theme_constant_override("separation", 8)
	card.add_child(how_box)
	how_box.add_child(_label("Cozy Bench", 60, INK, true))
	how_box.add_child(_label("Fix tired little gaming gadgets for the folks who love them.", 20, Color("6b4a32")))
	how_box.add_child(_spacer(4))
	how_box.add_child(_label("How it works", 22, INK, true))
	for line in [
		"1.  Each day, a few gadgets arrive with a note from their owner.",
		"2.  Open them up, find the fault, fix it, and put it back in order.",
		"3.  Earn coins for tools and bench treats in the Workshop.",
	]:
		how_box.add_child(_label(line, 19, INK))
	var play := _big_button("Play")
	play.pressed.connect(_show_select)
	column.add_child(play)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 14)
	column.add_child(row)
	var work := _wide_button("Workshop")
	work.size_flags_horizontal = SIZE_EXPAND_FILL
	work.custom_minimum_size = Vector2(0, 72)
	work.pressed.connect(_show_workshop)
	row.add_child(work)
	var shop_button := _wide_button("Shop & Settings")
	shop_button.size_flags_horizontal = SIZE_EXPAND_FILL
	shop_button.custom_minimum_size = Vector2(0, 72)
	shop_button.pressed.connect(_show_shop)
	row.add_child(shop_button)
	var pill := _coin_pill()
	pill.position = Vector2(520, 16)
	menu.add_child(pill)


# ---------------------------------------------------------------- gadget picker, by day

func _build_select() -> void:
	select_screen = Control.new()
	select_screen.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	select_screen.visible = false
	add_child(select_screen)
	var column := _screen_column(select_screen)
	var header_card := PanelContainer.new()
	header_card.add_theme_stylebox_override("panel", BarleyArt.paper_style(12))
	column.add_child(header_card)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	header_card.add_child(header)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(120, 72)
	back.pressed.connect(_show_menu)
	header.add_child(back)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	header.add_child(titles)
	select_title = _label("Day 1", 32, INK, true)
	titles.add_child(select_title)
	select_progress = _label("", 18, Color("6b4a32"))
	select_progress.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	titles.add_child(select_progress)
	header.add_child(_coin_pill())
	day_tabs = HFlowContainer.new()
	day_tabs.add_theme_constant_override("h_separation", 10)
	day_tabs.add_theme_constant_override("v_separation", 10)
	column.add_child(day_tabs)
	# Portrait: today's gadgets stack as wide cards in a scrolling list.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	cards_row = VBoxContainer.new()
	cards_row.size_flags_horizontal = SIZE_EXPAND_FILL
	cards_row.add_theme_constant_override("separation", 16)
	scroll.add_child(cards_row)
	select_status = _desk_label("", 19)
	select_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	select_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(select_status)


func _fill_days() -> void:
	for child in day_tabs.get_children():
		child.queue_free()
	var open := Workshop.open_days(Catalog.devices, Progress.completed)
	for day in Workshop.days(Catalog.devices):
		var tab := Button.new()
		tab.custom_minimum_size = Vector2(205, 72)
		var is_open := open.has(day)
		var done := Workshop.day_done(Catalog.devices, day, Progress.completed)
		tab.text = "Day %d%s" % [day, "  · done" if done else ("" if is_open else "  · locked")]
		if day == current_day:
			for state in ["normal", "hover", "pressed", "focus"]:
				tab.add_theme_stylebox_override(state, ThemeFactory.box(Color("f0d7a4"), 18))
			tab.add_theme_color_override("font_color", INK)
			tab.add_theme_color_override("font_hover_color", INK)
		elif not is_open:
			tab.modulate = Color(1, 1, 1, 0.55)
		var d: int = day
		tab.pressed.connect(func() -> void:
			if not Workshop.open_days(Catalog.devices, Progress.completed).has(d):
				select_status.text = "Fix every gadget from Day %d to open Day %d." % [d - 1, d]
				return
			current_day = d
			_fill_select()
		)
		day_tabs.add_child(tab)


func _fill_select() -> void:
	_fill_days()
	for child in cards_row.get_children():
		child.queue_free()
	var todays := Workshop.devices_on(Catalog.devices, current_day)
	var done := 0
	for device in todays:
		if Progress.is_complete(str(device.get("id", ""))):
			done += 1
		cards_row.add_child(_device_card(device))
	select_title.text = "Day %d at the bench" % current_day
	var total := 0
	for device in Catalog.devices:
		if Progress.is_complete(str(device.get("id", ""))):
			total += 1
	if done >= todays.size():
		select_progress.text = "Today's gadgets are all fixed. %d of %d overall." % [total, Catalog.devices.size()]
	else:
		select_progress.text = "%d of %d fixed today. Tap a gadget to read its note." % [done, todays.size()]
	_refresh_coins()


## The latest open day that still has something to fix, or the last open day.
func _pick_day() -> int:
	var open := Workshop.open_days(Catalog.devices, Progress.completed)
	for day in open:
		if not Workshop.day_done(Catalog.devices, day, Progress.completed):
			return day
	return open.back() if not open.is_empty() else 1


func _device_card(device: Dictionary) -> Control:
	var button := Button.new()
	button.custom_minimum_size = Vector2(0, 250)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, BarleyArt.paper_style(12))
	var device_id := str(device.get("id", ""))
	var repaired: bool = Progress.is_complete(device_id)
	var missing := Workshop.missing_tools(device, Progress.owned)
	button.pressed.connect(func() -> void:
		var still_missing := Workshop.missing_tools(device, Progress.owned)
		if not still_missing.is_empty():
			select_status.text = "%s needs the %s. You'll find it in the Workshop." % [device.get("name", "This gadget"), Workshop.tool_name(Catalog.shop, str(still_missing[0]))]
			return
		_open_device(device)
	)
	var row := HBoxContainer.new()
	row.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	row.offset_left = 14
	row.offset_top = 14
	row.offset_right = -14
	row.offset_bottom = -14
	row.add_theme_constant_override("separation", 16)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	button.add_child(row)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.mouse_filter = MOUSE_FILTER_IGNORE
	var thumb := DeviceThumb.new()
	thumb.device = device
	thumb.repaired = repaired
	thumb.stars = Progress.stars_for(device_id)
	thumb.look = Progress.look_for(device_id)
	thumb.custom_minimum_size = Vector2(250, 0)
	row.add_child(thumb)
	row.add_child(box)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_child(name_row)
	var name_label := _label(str(device.get("name", "")), 24, INK, true)
	name_label.size_flags_horizontal = SIZE_EXPAND_FILL
	name_row.add_child(name_label)
	name_row.add_child(_label(_kind_label(str(device.get("kind", ""))), 16, RUST))
	var owner: Dictionary = device.get("owner", {})
	var from := _label("From %s" % str(owner.get("name", "a friend")), 17, MOSS, true)
	box.add_child(from)
	var problem := _label("\"%s\"" % str(owner.get("problem", device.get("flavor", ""))), 16, Color(INK, 0.85))
	problem.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	problem.custom_minimum_size = Vector2(320, 0)
	box.add_child(problem)
	if not missing.is_empty() and not repaired:
		var need := _label("Needs the %s from the Workshop" % Workshop.tool_name(Catalog.shop, str(missing[0])), 16, Color("a0452f"), true)
		need.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		need.custom_minimum_size = Vector2(320, 0)
		box.add_child(need)
		thumb.modulate = Color(1, 1, 1, 0.6)
	return button


# ---------------------------------------------------------------- workshop: coins for tools and decorations

func _build_workshop() -> void:
	workshop = Control.new()
	workshop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	workshop.visible = false
	add_child(workshop)
	var column := _screen_column(workshop)
	var header_card := PanelContainer.new()
	header_card.add_theme_stylebox_override("panel", BarleyArt.paper_style(12))
	column.add_child(header_card)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 16)
	header_card.add_child(header)
	var back := Button.new()
	back.text = "Back"
	back.custom_minimum_size = Vector2(120, 72)
	back.pressed.connect(_show_menu)
	header.add_child(back)
	var titles := VBoxContainer.new()
	titles.size_flags_horizontal = SIZE_EXPAND_FILL
	titles.add_theme_constant_override("separation", 0)
	header.add_child(titles)
	titles.add_child(_label("Workshop", 32, INK, true))
	titles.add_child(_label("Spend coins on tools and bench treats.", 18, Color("6b4a32")))
	header.add_child(_coin_pill())
	# Portrait: tools on top, bench treats below, all in one scrolling column.
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	column.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 20)
	body.size_flags_horizontal = SIZE_EXPAND_FILL
	scroll.add_child(body)
	tools_box = VBoxContainer.new()
	tools_box.add_theme_constant_override("separation", 12)
	body.add_child(tools_box)
	var right := VBoxContainer.new()
	right.add_theme_constant_override("separation", 10)
	body.add_child(right)
	right.add_child(_desk_label("Bench treats", 22))
	decor_grid = GridContainer.new()
	decor_grid.columns = 4
	decor_grid.add_theme_constant_override("h_separation", 12)
	decor_grid.add_theme_constant_override("v_separation", 12)
	right.add_child(decor_grid)
	workshop_status = _desk_label("", 19)
	workshop_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	workshop_status.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	column.add_child(workshop_status)


func _fill_workshop() -> void:
	for child in tools_box.get_children():
		child.queue_free()
	for child in decor_grid.get_children():
		child.queue_free()
	tools_box.add_child(_desk_label("Tools", 22))
	for entry in Catalog.shop.get("tools", []):
		tools_box.add_child(_shop_card(entry, Vector2(0, 140), true))
	for entry in Catalog.shop.get("decor", []):
		decor_grid.add_child(_shop_card(entry, Vector2(152, 196), false))
	_refresh_coins()


func _shop_card(entry: Dictionary, card_size: Vector2, is_tool: bool) -> Control:
	var id := str(entry.get("id", ""))
	var owned: bool = Progress.owns(id)
	var in_use: bool = Progress.decor.get(str(entry.get("spot", "")), "") == id
	var button := Button.new()
	button.custom_minimum_size = card_size
	for state in ["normal", "hover", "pressed", "focus"]:
		button.add_theme_stylebox_override(state, BarleyArt.paper_style(10))
	button.pressed.connect(func() -> void: _shop_pressed(entry))
	var box := BoxContainer.new()
	box.vertical = not is_tool
	box.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	box.offset_left = 10
	box.offset_top = 10
	box.offset_right = -10
	box.offset_bottom = -8
	box.mouse_filter = MOUSE_FILTER_IGNORE
	box.add_theme_constant_override("separation", 8)
	button.add_child(box)
	var icon := Control.new()
	icon.custom_minimum_size = Vector2(110, 110) if is_tool else Vector2(0, 92)
	icon.mouse_filter = MOUSE_FILTER_IGNORE
	icon.draw.connect(func() -> void:
		var r := Rect2(Vector2.ZERO, icon.size)
		Paint.round_rect(icon, r, 14, Color("f2cc8f"), Color("e2bd87"))
		if is_tool:
			_draw_shop_tool(icon, r.grow(-12), id)
		else:
			BenchDecor.draw_item(icon, r.grow(-8), entry, 0.0)
	)
	box.add_child(icon)
	var text := VBoxContainer.new()
	text.mouse_filter = MOUSE_FILTER_IGNORE
	text.size_flags_horizontal = SIZE_EXPAND_FILL
	text.add_theme_constant_override("separation", 2)
	box.add_child(text)
	var name_label := _label(str(entry.get("name", id)), 19 if is_tool else 16, INK, true)
	name_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.add_child(name_label)
	if is_tool:
		var blurb := _label(str(entry.get("blurb", "")), 15, Color(INK, 0.8))
		blurb.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		blurb.custom_minimum_size = Vector2(380, 0)
		text.add_child(blurb)
	var state := "%d coins" % int(entry.get("price", 0))
	var state_color := RUST
	if owned and is_tool:
		state = "On your rack"
		state_color = MOSS
	elif in_use:
		state = "On the bench"
		state_color = MOSS
	elif owned:
		state = "Tap to put out"
		state_color = MOSS
	text.add_child(_label(state, 15, state_color, true))
	return button


func _shop_pressed(entry: Dictionary) -> void:
	var id := str(entry.get("id", ""))
	var name := str(entry.get("name", id))
	if Progress.owns(id):
		if entry.has("spot"):
			Progress.toggle_decor(entry)
			workshop_status.text = ("%s is on the bench." if Progress.decor.get(str(entry["spot"]), "") == id else "%s is back in the cupboard.") % name
			_fill_workshop()
		else:
			workshop_status.text = "The %s is already on your rack." % name
		return
	var price := int(entry.get("price", 0))
	if Progress.coins < price:
		workshop_status.text = "%s costs %d coins. Fixing gadgets, or fixing one again, earns more." % [name, price]
		return
	if Progress.buy(entry):
		workshop_status.text = ("The %s is on your rack. New repairs are open!" if not entry.has("spot") else "%s is on the bench. Lovely.") % name
		repair.audio.play("snap")
		_fill_workshop()


func _draw_shop_tool(ci: Control, r: Rect2, id: String) -> void:
	var cy := r.get_center().y
	if id == "iron":
		Paint.round_rect(ci, Rect2(r.position.x, cy - 12, 46, 24), 10, Color("6f8f9a"), Color("4e6a74"))
		ci.draw_line(Vector2(r.position.x + 46, cy), Vector2(r.end.x - 10, cy), Color("cfc8be"), 5.0, true)
		Paint.glow(ci, Vector2(r.end.x - 6, cy), 18, Color(1.0, 0.6, 0.2, 0.7))
		ci.draw_colored_polygon(PackedVector2Array([Vector2(r.end.x - 14, cy - 4), Vector2(r.end.x, cy), Vector2(r.end.x - 14, cy + 4)]), Color("ffb347"))
	else:
		var cup := Vector2(r.end.x - 24, cy)
		ci.draw_line(Vector2(r.position.x + 8, cy), cup, Color("e8d3ad"), 9.0, true)
		ci.draw_circle(cup, 22, Color("c0563f"))
		ci.draw_circle(cup, 15, Color("e07a5f"))


# ---------------------------------------------------------------- settings and placeholder store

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
	var note := _label("No ads and no real-money purchases in this version. Coins are earned by fixing gadgets and spent in the Workshop. The buttons below are placeholders so Google Play Billing can be added later.", 16, RUST)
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
	mute.custom_minimum_size = Vector2(160, 72)
	mute.button_pressed = Progress.muted
	mute.toggled.connect(func(on: bool) -> void:
		Progress.muted = on
		Progress.save_data()
	)
	toggles.add_child(mute)
	var shake := CheckBox.new()
	shake.text = "Gentle screen shake"
	shake.custom_minimum_size = Vector2(280, 72)
	shake.button_pressed = Progress.shake
	shake.toggled.connect(func(on: bool) -> void:
		Progress.shake = on
		Progress.save_data()
	)
	toggles.add_child(shake)
	var tips := Button.new()
	tips.text = "Show the how-to card again"
	tips.custom_minimum_size = Vector2(0, 72)
	tips.pressed.connect(func() -> void:
		Progress.intro_seen = false
		Progress.save_data()
		shop_status.text = "The how-to card will show on your next repair."
	)
	column.add_child(tips)
	var back := _wide_button("Back")
	back.pressed.connect(_show_menu)
	column.add_child(back)


# ---------------------------------------------------------------- screen switching

func _show_only(screen: Control) -> void:
	for s in [menu, select_screen, shop, workshop]:
		s.visible = s == screen
	repair_flat.visible = false
	repair_3d.visible = false
	backdrop.visible = true
	_refresh_coins()


func _show_menu() -> void:
	_set_hero()
	_show_only(menu)


func _show_select() -> void:
	current_day = _pick_day()
	select_status.text = ""
	backdrop.hero = {}
	backdrop.queue_redraw()
	_show_only(select_screen)
	_fill_select()


func _show_shop() -> void:
	shop_status.text = ""
	backdrop.hero = {}
	_show_only(shop)


func _show_workshop() -> void:
	workshop_status.text = ""
	backdrop.hero = {}
	_show_only(workshop)
	_fill_workshop()


func _open_device(device: Dictionary) -> void:
	current_device_id = str(device.get("id", ""))
	backdrop.visible = false
	menu.visible = false
	select_screen.visible = false
	shop.visible = false
	workshop.visible = false
	var other: Control = repair_flat if Bench3D.has_model(device) else repair_3d
	other.visible = false
	repair = repair_3d if Bench3D.has_model(device) else repair_flat
	repair.start(device, Catalog.layout, Catalog.steps)


## After a repair, jump to the next gadget that still needs fixing and can be opened.
func _open_next() -> void:
	var devices: Array = Catalog.devices
	var start := 0
	for i in devices.size():
		if str(devices[i].get("id", "")) == current_device_id:
			start = i + 1
			break
	for k in devices.size():
		var device: Dictionary = devices[(start + k) % devices.size()]
		var id := str(device.get("id", ""))
		if not Progress.is_complete(id) and Workshop.playable(device, devices, Progress.completed, Progress.owned):
			_open_device(device)
			return
	_show_select()


func _set_hero() -> void:
	var hero: Dictionary = {}
	for device in Catalog.devices:
		if Progress.is_complete(str(device.get("id", ""))):
			hero = device
	if hero.is_empty() and not Catalog.devices.is_empty():
		hero = Catalog.devices[0]
	backdrop.hero = hero
	backdrop.queue_redraw()


# ---------------------------------------------------------------- small helpers

func _coin_pill() -> Control:
	var pill := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.98, 0.93, 0.85, 0.95)
	style.set_corner_radius_all(24)
	style.content_margin_left = 12
	style.content_margin_right = 18
	style.content_margin_top = 6
	style.content_margin_bottom = 6
	pill.add_theme_stylebox_override("panel", style)
	pill.size_flags_vertical = SIZE_SHRINK_CENTER
	pill.mouse_filter = MOUSE_FILTER_IGNORE
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.mouse_filter = MOUSE_FILTER_IGNORE
	pill.add_child(row)
	var coin := Control.new()
	coin.custom_minimum_size = Vector2(32, 32)
	coin.mouse_filter = MOUSE_FILTER_IGNORE
	coin.draw.connect(func() -> void:
		var c := coin.size * 0.5
		coin.draw_circle(c + Vector2(0, 2), 15, Color("b07a2a"))
		coin.draw_circle(c, 15, Color("f2b950"))
		coin.draw_circle(c, 10, Color("f8d77c"))
		coin.draw_colored_polygon(Paint.star_points(c, 7, 3, 5), Color("e6a23c"))
	)
	row.add_child(coin)
	var label := _label("0", 24, INK, true)
	row.add_child(label)
	coin_labels.append(label)
	return pill


func _refresh_coins() -> void:
	for label in coin_labels:
		if is_instance_valid(label):
			label.text = str(Progress.coins)


func _screen_column(parent: Control) -> VBoxContainer:
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	margin.add_theme_constant_override("margin_left", 28)
	margin.add_theme_constant_override("margin_right", 28)
	margin.add_theme_constant_override("margin_top", 16)
	margin.add_theme_constant_override("margin_bottom", 16)
	parent.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", 14)
	margin.add_child(column)
	return column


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
			return "Capture box"
		"mic":
			return "Mic"
		"stick":
			return "Arcade stick"
		"gamepad":
			return "Gamepad"
		"keypad":
			return "Keypad"
		"speaker":
			return "Speaker"
		_:
			return "Gadget"


func _soft_panel(_color: Color) -> StyleBox:
	return BarleyArt.paper_style(24)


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
	button.custom_minimum_size = Vector2(0, 72)
	button.size_flags_horizontal = SIZE_EXPAND_FILL
	return button


## Same cream ink button as Back, Hint and Reset on the bench.
func _big_button(text: String) -> Button:
	var button := _wide_button(text)
	button.custom_minimum_size = Vector2(0, 80)
	button.add_theme_font_override("font", Paint.bold())
	button.add_theme_font_size_override("font_size", 30)
	return button


func _desk_label(text: String, font_size: int) -> Label:
	var label := _label(text, font_size, CREAM, true)
	label.add_theme_color_override("font_shadow_color", INK)
	label.add_theme_constant_override("shadow_outline_size", 6)
	return label


func _spacer(height: float) -> Control:
	var spacer := Control.new()
	spacer.custom_minimum_size = Vector2(0, height)
	return spacer
