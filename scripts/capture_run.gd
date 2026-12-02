extends RefCounted

## Walks the installed game from the title to the painted bench and holds each
## screen until ci/emulator_capture.sh drops user://capture_next. Armed only
## when user://capture exists, which the emulator plants with run-as.

const RepairBoard = preload("res://scripts/repair_board.gd")
const MatParts = preload("res://scripts/mat_parts.gd")

var shell
var active := false
var stage_i := 0
var frames := 0
var announced := false
var prepared := {}
const STAGES := ["menu", "select", "walter", "whole", "mid", "apart", "clean"]


func armed() -> bool:
	return FileAccess.file_exists("user://capture")


func attach(host) -> void:
	shell = host
	active = true


func tick() -> void:
	if not active or shell == null:
		return
	_quiet_guide()
	if stage_i >= STAGES.size():
		active = false
		return
	var stage := str(STAGES[stage_i])
	if not announced:
		if not prepared.has(stage):
			if not _enter(stage):
				print("CAPTURE_FAIL %s" % stage)
				active = false
				return
			prepared[stage] = true
			frames = 0
		if stage == "clean" and shell.repair.clean_stage.phase != "closeup":
			return
		frames += 1
		if frames < 8:
			return
		print("CAPTURE_STAGE %s" % stage)
		_save_viewport(stage)
		announced = true
		return
	if not FileAccess.file_exists("user://capture_next"):
		return
	DirAccess.remove_absolute(ProjectSettings.globalize_path("user://capture_next"))
	announced = false
	frames = 0
	stage_i += 1
	if stage_i >= STAGES.size():
		print("CAPTURE_DONE")
		active = false


func _save_viewport(stage: String) -> void:
	var tex: ViewportTexture = shell.get_viewport().get_texture()
	if tex == null:
		print("CAPTURE_VIEWPORT %s none" % stage)
		return
	var img: Image = tex.get_image()
	if img == null:
		print("CAPTURE_VIEWPORT %s empty" % stage)
		return
	var err: int = img.save_png("user://frame_%s.png" % stage)
	print("CAPTURE_VIEWPORT %s %dx%d err=%s" % [stage, img.get_width(), img.get_height(), err])


func _enter(stage: String) -> bool:
	match stage:
		"menu":
			shell._show_menu()
			return true
		"select":
			shell._show_select()
			return true
		"walter":
			return _open_barley()
		"whole":
			return _show_closed_bench()
		"mid":
			return _lift_until_back()
		"apart":
			return _lift_the_rest()
		"clean":
			shell.repair.clean_stage.phase = "idle"
			shell.repair.queue_redraw()
			return true
	return false


func _open_barley() -> bool:
	if Catalog.devices.is_empty():
		return false
	var device: Dictionary = Catalog.devices[0]
	if str(device.get("id", "")) != "barley_brick":
		return false
	shell._open_device(device)
	return shell.repair != null and shell.repair.arrival.visible


func _show_closed_bench() -> bool:
	var view = shell.repair
	if view == null or view.session == null:
		return false
	view.pending_intro = false
	view.arrival.visible = false
	view.intro.visible = false
	view.queue_redraw()
	return true


func _lift_until_back() -> bool:
	var view = shell.repair
	if view == null or view.session == null:
		return false
	if not _unscrew(view):
		return false
	# Lift one cover at a time. apply_hint would pop every cover off at once.
	if not _lift(view, 4):
		return false
	view.queue_redraw()
	return bool(view.session.panels_off.get("back_cover", false)) and not _all_off(view.session)


func _lift_the_rest() -> bool:
	var view = shell.repair
	if view == null or view.session == null:
		return false
	var guard := 0
	while not _all_off(view.session) and guard < 16:
		guard += 1
		if not _lift(view, 1):
			return false
	# Hold the mat. The clean step would otherwise open the close-up on its own.
	view.clean_stage.phase = "apart"
	view.queue_redraw()
	return _all_off(view.session)


func _unscrew(view) -> bool:
	var guard := 0
	while str(view.session.current_step()) == "unscrew" and guard < 12:
		guard += 1
		if not RepairBoard.apply_hint(view.session):
			return false
	return str(view.session.current_step()) == "open_shell"


func _lift(view, count: int) -> bool:
	view.session.pick_tool("pry")
	var lifted := 0
	while lifted < count:
		var nxt: Dictionary = MatParts.next_panel(view.session)
		if nxt.is_empty():
			return false
		if not view.session.lift_panel(str(nxt.get("id", ""))):
			return false
		lifted += 1
	return true


func _all_off(session) -> bool:
	if session.panels_off.is_empty():
		return false
	for id in session.panels_off.keys():
		if not bool(session.panels_off[id]):
			return false
	return true


func _quiet_guide() -> void:
	var view = shell.repair
	if view == null or view.session == null:
		return
	view.last_progress = view.anim_t
	view.queue_redraw()
