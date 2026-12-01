extends RefCounted

## "Fix the board": drag the iron along every line. Finished lines stay finished
## when the finger lifts. The heat bar is only a picture; it can never fail the repair.
## Skip is always on screen and never asks for anything.

const Paint = preload("res://scripts/paint.gd")

const BOARD := Rect2(0, 130, 720, 934)
const SKIP := Rect2(24, 148, 210, 84)
const HEADER := Rect2(250, 148, 446, 84)
const HEAT := Rect2(48, 980, 624, 40)
const TOLERANCE := 48.0
const JOINT_REACH := 44.0

var heat := 0.18
var armed := {}
var just_finished := false


func reset() -> void:
	heat = 0.18
	armed.clear()
	just_finished = false


func tick(delta: float, dragging: bool) -> void:
	if dragging:
		heat = minf(1.0, heat + delta * 0.45)
	else:
		heat = maxf(0.15, heat - delta * 0.2)


func pointer_down(session, point: Vector2) -> String:
	if str(session.tool) != "iron":
		return "Pick up the iron and drag it along a line. Skip is there if you'd rather not."
	_follow(session, point)
	return ""


func pointer_move(session, point: Vector2) -> void:
	if str(session.current_step()) != "solder" or str(session.tool) != "iron":
		return
	_follow(session, point)


func lift() -> void:
	# Finished lines live on the session. Lifting only ends the stroke.
	pass


func take_finished() -> bool:
	var done := just_finished
	just_finished = false
	return done


func draw(canvas: CanvasItem, session, _now: float) -> void:
	canvas.draw_rect(BOARD, Color("1e6b45"))
	for i in 9:
		var y := 220.0 + float(i) * 78.0
		canvas.draw_line(Vector2(36, y), Vector2(684, y), Color(1, 1, 1, 0.05), 2.0)
	var lines: Array = session.trace_lines()
	for i in lines.size():
		var a: Vector2 = session.trace_joint(str(lines[i][0]))
		var b: Vector2 = session.trace_joint(str(lines[i][1]))
		var done: bool = session.lines_done.get(str(i), false)
		var col := Color("f2cc8f") if done else Color("d7f5e3")
		canvas.draw_line(a, b, Color(0, 0, 0, 0.25), 18.0, true)
		canvas.draw_line(a, b, col, 10.0, true)
	var joints: Dictionary = session.trace_joints()
	for id in joints.keys():
		var at: Vector2 = session.trace_joint(str(id))
		canvas.draw_arc(at, 36.0, 0, TAU, 32, Color(1, 1, 1, 0.28), 3.0, true)
		canvas.draw_circle(at, 16.0, Color("e7c56b"))
		canvas.draw_circle(at, 8.0, Color("f6ebd7"))
	var left := _lines_left(session)
	var word := "line" if left == 1 else "lines"
	Paint.text_center(canvas, HEADER, "%d %s left" % [left, word], 34, Color("f6ebd7"), true)
	Paint.round_rect(canvas, SKIP, 18, Color("f6ebd7"), Color("e7d3b0"))
	Paint.text_center(canvas, SKIP, "Skip", 30, Color("3a2e26"), true)
	Paint.round_rect(canvas, HEAT, 14, Color(0, 0, 0, 0.28), Color(0, 0, 0, 0.28))
	var fill := HEAT
	fill.size.x = maxf(16.0, HEAT.size.x * heat)
	var hot := Color("e07a5f").lerp(Color("f2b950"), heat)
	Paint.round_rect(canvas, fill, 14, hot, hot)
	Paint.text_center(canvas, Rect2(HEAT.position.x, HEAT.position.y - 28, HEAT.size.x, 24), "Heat", 16, Color(1, 1, 1, 0.7), true)


static func joint_pad(at: Vector2) -> Rect2:
	return Rect2(at - Vector2(36, 36), Vector2(72, 72))


static func segment_length(a: Vector2, b: Vector2) -> float:
	return a.distance_to(b)


func _follow(session, point: Vector2) -> void:
	var lines: Array = session.trace_lines()
	for i in lines.size():
		var key := str(i)
		if session.lines_done.get(key, false):
			continue
		var a: Vector2 = session.trace_joint(str(lines[i][0]))
		var b: Vector2 = session.trace_joint(str(lines[i][1]))
		if _distance_to_segment(point, a, b) > TOLERANCE:
			continue
		if point.distance_to(a) <= JOINT_REACH:
			armed[key + "a"] = true
		if point.distance_to(b) <= JOINT_REACH:
			armed[key + "b"] = true
		var reached := false
		if armed.get(key + "a", false) and point.distance_to(b) <= JOINT_REACH:
			reached = true
		if armed.get(key + "b", false) and point.distance_to(a) <= JOINT_REACH:
			reached = true
		if reached and session.finish_line(i):
			just_finished = true


func _lines_left(session) -> int:
	var left := 0
	for flag in session.lines_done.values():
		if not flag:
			left += 1
	return left


func _distance_to_segment(point: Vector2, a: Vector2, b: Vector2) -> float:
	var span := b - a
	var length_sq := span.length_squared()
	if length_sq < 0.001:
		return point.distance_to(a)
	var t := clampf((point - a).dot(span) / length_sq, 0.0, 1.0)
	return point.distance_to(a + span * t)
