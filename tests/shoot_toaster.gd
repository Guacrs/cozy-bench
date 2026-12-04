extends SceneTree

## Desktop frames of the toaster, the same way tests/shoot_frames.gd grabs a
## window. Not part of the headless suite.

const RepairBoard = preload("res://scripts/repair_board.gd")
const Bench3D = preload("res://scripts/bench3d.gd")
const CleanStage = preload("res://scripts/clean_stage.gd")


func _init() -> void:
	call_deferred("_go")


func _go() -> void:
	DisplayServer.window_set_size(Vector2i(720, 1280))
	root.size = Vector2i(720, 1280)
	var progress = root.get_node("Progress")
	progress.intro_seen = true
	if progress.has_method("grant_all_tools"):
		progress.grant_all_tools()
	var main: Node = load("res://scenes/main.tscn").instantiate()
	root.add_child(main)
	await process_frame
	await process_frame
	main._show_select()
	await _frames(6)
	_save("toaster-menu.png")

	var device: Dictionary = root.get_node("Catalog").devices[0]
	main._open_device(device)
	var v = main.repair
	if v.arrival.visible:
		v._dismiss_arrival()
	v.intro.visible = false
	v.tutorial = false
	v._progress_made()
	await _frames(8)
	_save("toaster-dirty.png")

	var s = v.session
	while str(s.current_step()) == "unscrew":
		RepairBoard.apply_hint(s)
	s.pick_tool("pry")
	s.lift_panel("base_plate")
	v.orient = Bench3D.showcase("bottom")
	v._progress_made()
	await _frames(8)
	_save("toaster-base-off.png")

	while str(s.current_step()) == "open_shell":
		RepairBoard.apply_hint(s)
	v.orient = Bench3D.rest()
	v._progress_made()
	await _frames(6)
	_save("toaster-apart.png")

	v.clean_stage.prepare(s)
	v.clean_stage._enter_closeup(s)
	v.clean_stage.slide = 1.0
	s.pick_tool(s.clean_tool(v.clean_stage.shown_id))
	var rect := CleanStage.PART
	var top := rect.position.y + 8.0
	var bot := rect.end.y - 8.0
	var left := rect.position.x + 8.0
	var right := rect.end.x - 8.0
	var first := true
	for row in 10:
		var y := top + (bot - top) * float(row) / 9.0
		var from_x := left if row % 2 == 0 else right
		var to_x := right if row % 2 == 0 else left
		for k in 8:
			var point := Vector2(lerpf(from_x, to_x, float(k) / 7.0), y)
			if first:
				v.clean_stage.pointer_down(s, point)
				first = false
			else:
				v.clean_stage.pointer_move(s, point)
	v.queue_redraw()
	await _frames(4)
	_save("toaster-cleaned.png")

	while str(s.current_step()) != "power_on" and not s.is_complete():
		RepairBoard.apply_hint(s)
	v.clean_stage.phase = "idle"
	v.orient = Bench3D.rest()
	v._progress_made()
	await _frames(10)
	_save("toaster-fixed.png")
	print("SHOOT_DONE")
	quit(0)


func _frames(n: int) -> void:
	for _i in n:
		await process_frame


func _save(file_name: String) -> void:
	var image := root.get_texture().get_image()
	var path := "/opt/cursor/artifacts/%s" % file_name
	DirAccess.make_dir_recursive_absolute("/opt/cursor/artifacts")
	var err := image.save_png(path)
	var mid := image.get_pixel(360, 400) if image.get_width() > 360 else Color.BLACK
	print("FRAME %s %dx%d err=%d pixel=%s" % [path, image.get_width(), image.get_height(), err, mid])
