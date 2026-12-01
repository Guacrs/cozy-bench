extends SceneTree

## 720x1280 frames of an early, half-full and full take-apart mat.
## Not part of the headless suite.

const MatParts = preload("res://scripts/mat_parts.gd")


func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	root.size = Vector2i(720, 1280)
	var progress = root.get_node("Progress")
	progress.intro_seen = true
	if progress.has_method("grant_all_tools"):
		progress.grant_all_tools()
	var catalog = root.get_node("Catalog")
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	for gadget_id in ["willow_pad", "clover_clip"]:
		var device: Dictionary = {}
		for item in catalog.devices:
			if str(item.get("id", "")) == gadget_id:
				device = item
				break
		main._open_device(device)
		var v = main.repair
		if v.arrival.visible:
			v._dismiss_arrival()
		v.intro.visible = false
		v.last_progress = 100000.0
		var parts: Array = MatParts.list(device)
		var total := parts.size()
		var screws := 0
		for part in parts:
			if str(part.get("role", "")) == "screw":
				screws += 1
		await _shoot(v, device, parts, 2, "%s-early.png" % gadget_id)
		# Half the pieces, and at least the screws plus two covers, so the mat is actually filling.
		var half: int = maxi(int(total / 2.0), screws + 2)
		await _shoot(v, device, parts, half, "%s-half.png" % gadget_id)
		await _shoot(v, device, parts, total, "%s-full.png" % gadget_id)
	print("SHOOT_MAT_DONE")
	quit(0)


func _shoot(v, device: Dictionary, parts: Array, removed: int, file_name: String) -> void:
	var s = v.session
	_reset(s, device)
	var count := 0
	for part in parts:
		if count >= removed:
			break
		_remove(s, part)
		count += 1
	if removed >= parts.size():
		s.shell_open = true
	# A finished take-apart would start the clean close-up. Hold that off so the full mat stays visible.
	v.clean_stage.reset()
	v.set_process(false)
	v.queue_redraw()
	await process_frame
	await process_frame
	var image := root.get_texture().get_image()
	var path := "/opt/cursor/artifacts/%s" % file_name
	DirAccess.make_dir_recursive_absolute("/opt/cursor/artifacts")
	var err := image.save_png(path)
	print("FRAME %s %dx%d err=%d removed=%d" % [path, image.get_width(), image.get_height(), err, removed])


func _reset(s, device: Dictionary) -> void:
	for id in device.get("screws", []):
		s.screws_out[str(id)] = false
		s.screws_in[str(id)] = false
	for id in MatParts.panel_ids(device):
		s.panels_off[str(id)] = false
		s.panels_back[str(id)] = false
	s.face_out = false
	s.face_in = false
	s.battery_out = false
	s.battery_in = false
	s.shield_off = false
	s.shield_back = false
	s.shell_open = false
	s.shell_closed = false
	for id in s.ribbons_open.keys():
		s.ribbons_open[id] = false
		s.ribbons_shut[id] = false


func _remove(s, part: Dictionary) -> void:
	var id := str(part.get("id", ""))
	match str(part.get("role", "")):
		"screw":
			s.screws_out[id] = true
		"panel":
			s.panels_off[id] = true
		"face":
			s.face_out = true
		"battery":
			s.battery_out = true
		"ribbon":
			s.ribbons_open[id] = true
		"shield":
			s.shield_off = true
