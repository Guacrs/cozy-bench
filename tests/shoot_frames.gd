extends SceneTree

## Saves 720x1280 frames of the cleaning close-up, the between-parts mat
## and the trace board. Not part of the headless suite.

const RepairBoard = preload("res://scripts/repair_board.gd")
const CleanStage = preload("res://scripts/clean_stage.gd")


func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	root.size = Vector2i(720, 1280)
	var progress = root.get_node("Progress")
	progress.intro_seen = true
	if progress.has_method("grant_all_tools"):
		progress.grant_all_tools()
	var catalog = root.get_node("Catalog")
	var device: Dictionary = {}
	for item in catalog.devices:
		if item.get("model", null) is Dictionary:
			continue
		if not item.get("solder", []).is_empty():
			device = item
			break
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	main._open_device(device)
	var v = main.repair
	if v.arrival.visible:
		v._dismiss_arrival()
	v.intro.visible = false
	var s = v.session
	while str(s.current_step()) != "clean" and not s.is_complete():
		RepairBoard.apply_hint(s)
	v.clean_stage.prepare(s)
	v.clean_stage.phase = "overview"
	v.clean_stage.phase_left = 30.0
	v.queue_redraw()
	await process_frame
	await process_frame
	_save("clean-overview.png")

	v.clean_stage._enter_closeup(s)
	v.clean_stage.slide = 1.0
	s.pick_tool(s.clean_tool(v.clean_stage.shown_id))
	var rect := CleanStage.PART
	for band in 2:
		var y := rect.position.y + rect.size.y * (0.42 + float(band) * 0.16)
		for k in 8:
			var point := Vector2(rect.position.x + 24.0 + (rect.size.x - 48.0) * float(k) / 7.0, y)
			if band == 0 and k == 0:
				v.clean_stage.pointer_down(s, point)
			else:
				v.clean_stage.pointer_move(s, point)
	v.queue_redraw()
	await process_frame
	_save("clean-closeup.png")

	while str(s.current_step()) != "solder" and not s.is_complete():
		RepairBoard.apply_hint(s)
	v.clean_stage.phase = "idle"
	v.queue_redraw()
	await process_frame
	await process_frame
	_save("trace-board.png")
	print("SHOOT_DONE ", device.get("id", ""))
	quit(0)


func _save(file_name: String) -> void:
	var image := root.get_texture().get_image()
	var path := "/opt/cursor/artifacts/%s" % file_name
	DirAccess.make_dir_recursive_absolute("/opt/cursor/artifacts")
	var err := image.save_png(path)
	var mid := image.get_pixel(360, 500) if image.get_width() > 0 else Color.BLACK
	print("FRAME %s %dx%d err=%d pixel=%s" % [path, image.get_width(), image.get_height(), err, mid])
