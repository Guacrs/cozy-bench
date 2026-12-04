extends RefCounted

## Plays every 3D gadget start to finish through the real 3D repair screen with
## synthetic touches. Hidden pieces are found the way a player finds them: by
## dragging the gadget around until that side faces the camera. The hint only
## picks which piece comes next; spinning, twisting, prying, scrubbing, pulling,
## dragging and holding are all done with real input events.

const Reach = preload("res://scripts/reach.gd")
const CleanStage = preload("res://scripts/clean_stage.gd")
const Bench3D = preload("res://scripts/bench3d.gd")
const View3D = preload("res://scripts/repair_view_3d.gd")
const MatParts = preload("res://scripts/mat_parts.gd")

var v
var L: Dictionary
var failures := 0
var spins := 0
var checked := {}


func run(main: Node, devices: Array, layout: Dictionary) -> int:
	failures = 0
	L = layout
	var played := 0
	for device in devices:
		if not Bench3D.has_model(device):
			continue
		played += 1
		main._open_device(device)
		v = main.repair
		_expect(v.get_script() == View3D, "%s opens on the 3D bench" % device["id"])
		if v.arrival.visible:
			v._dismiss_arrival()
		v.intro.visible = false
		spins = 0
		checked.clear()
		if not MatParts.by_id(device, "back_cover").is_empty():
			checked["wants_cover"] = true
		_hidden_until_turned(device)
		_quiet_and_lefty(device)
		var result := _play(device)
		var ok: bool = result == "ok" and v.session.is_complete() and v.session.slips == 0
		_expect(ok, "3D touch playthrough finishes %s (%s, slips %d)" % [device["id"], result, v.session.slips])
		_expect(v.session.stars() == 3, "3D touch playthrough earns three stars on %s" % device["id"])
		_expect(spins > 0, "%s had to be turned over to finish (%d spins)" % [device["id"], spins])
		_tick(2.0)
		_expect((v.orient * Vector3(0, 0, 1)).dot(Bench3D.rest() * Vector3(0, 0, 1)) > 0.99, "%s turns back to its front once it's put back together" % device["id"])
		if ok:
			if v._celebrate_tween != null and v._celebrate_tween.is_valid():
				v._celebrate_tween.custom_step(3.0)
			_expect(v.offer.visible, "%s offers the optional polish after power-on" % device["id"])
			v._skip_polish()
			_expect(v.overlay.visible, "%s reaches the thank-you card" % device["id"])
		v.celebrating = false
		v.overlay.visible = false
		v.visible = false
	if played == 0:
		_expect(true, "Barley Brick is painted flat art, so no catalog gadget uses the 3D bench")
		return failures
	if checked.has("wants_cover"):
		checked.erase("wants_cover")
		_expect(checked.size() == 3, "the back cover was followed off, through cleaning and back on (%s)" % str(checked.keys()))
	return failures


## From the front, the back screws can't be touched. Tapping there is free and
## says to turn the gadget over.
func _hidden_until_turned(device: Dictionary) -> void:
	var s = v.session
	var back_id := ""
	for raw in device.get("screws", []):
		if str(Bench3D.screw_spec(device, str(raw)).get("face", "")) == "back":
			back_id = str(raw)
			break
	if back_id.is_empty():
		return
	_select_tool(str(s.screw_head(back_id)))
	var p := Bench3D.project(v.orient, Bench3D.screw_point(device, back_id))
	_twist(Vector2(p.x, p.y))
	_expect(not s.screws_out[back_id] and s.slips == 0, "a back screw can't be twisted out while the front faces you")
	# Circling there turned the gadget a little; set it back as it arrived.
	v.orient = Bench3D.rest()
	_tap(Vector2(p.x, p.y))
	_expect(v.toast_text.begins_with("Turn it over") and s.slips == 0, "tapping a hidden spot gently says to turn it over (%s)" % v.toast_text)
	_select_tool("hand")


## No prompt on every step: the card stays quiet until a pause (shorter on the
## very first gadget). Screws loosen counterclockwise only, even after turning.
func _quiet_and_lefty(device: Dictionary) -> void:
	var s = v.session
	v._progress_made()
	_expect(not v._guide_on(), "the 3D card stays quiet while the player is busy")
	var was: bool = v.tutorial
	v.tutorial = true
	v.last_progress = v._now() - 3.0
	_expect(v._guide_on(), "on the very first gadget, help shows after a short pause")
	v.tutorial = false
	_expect(not v._guide_on(), "later gadgets wait longer before helping")
	v.tutorial = was
	v._progress_made()
	var id := ""
	for raw in device.get("screws", []):
		if str(Bench3D.screw_spec(device, str(raw)).get("face", "")) == "back":
			id = str(raw)
			break
	if id.is_empty() and not device.get("screws", []).is_empty():
		id = str(device["screws"][0])
	var t := _bring("screw_%s" % id)
	_expect(not t.is_empty(), "a screw can be turned into view")
	if t.is_empty():
		return
	_select_tool(str(s.screw_head(id)))
	_twist(t["center"], false)
	_twist(t["center"], false)
	_expect(not s.screws_out[id] and s.slips == 0, "on the 3D bench, clockwise doesn't loosen a screw")
	_expect(v.toast_text.begins_with("Lefty-loosey"), "on the 3D bench, the wrong way gently says lefty-loosey")
	_select_tool("hand")


func _play(device: Dictionary) -> String:
	var s = v.session
	var guard := 0
	while not s.is_complete():
		guard += 1
		if guard > 200:
			return "ran out of moves at %s" % s.current_step()
		var hint: Dictionary = s.hint()
		var target := str(hint.get("target", ""))
		var step: String = s.current_step()
		_select_tool(str(hint.get("tool", "hand")))
		var before := _snapshot()
		if not _touch(target, step):
			return "could not bring %s into view at %s" % [target, step]
		_tick(0.5)
		if _snapshot() == before:
			return "touching %s at %s changed nothing" % [target, step]
		_check_pieces(device, step)
	return "ok"


## The pieces on the mat are the model's own: the back cover leaves the 3D
## gadget when it's pried, sits on its spot dirty until it's cleaned, and is
## back on the model once it's put back.
func _check_pieces(device: Dictionary, step: String) -> void:
	var s = v.session
	var cover: Dictionary = MatParts.by_id(device, "back_cover")
	if cover.is_empty():
		return
	if step == "open_shell" and s.shell_open and not checked.has("off"):
		checked["off"] = true
		_expect(not v.model.cover.visible, "%s: the back cover is gone from the 3D gadget once it's pried off" % device["id"])
		_expect(MatParts.parked(s, cover), "%s: the back cover is waiting on its mat spot" % device["id"])
		_expect(v._piece_dirt("back_cover") > 0.0, "%s: the back cover on the mat is still dirty before cleaning" % device["id"])
		var taken := 0
		for part in MatParts.list(device):
			if MatParts.is_out(s, part):
				taken += 1
		_expect(taken == MatParts.list(device).size(), "%s: everything on the mat came off the gadget (%d of %d)" % [device["id"], taken, MatParts.list(device).size()])
	if step == "clean" and bool(s.grime_done.get("back_cover", false)) and not checked.has("clean"):
		checked["clean"] = true
		_expect(v._piece_dirt("back_cover") == 0.0, "%s: the back cover is clean on the mat once scrubbed" % device["id"])
		var smudged := false
		for smudge in v.model.cover_dirt:
			smudged = smudged or smudge.visible
		_expect(not smudged, "%s: the 3D back cover loses its smudges once cleaned" % device["id"])
	if step == "close_shell" and s.shell_closed and not checked.has("back"):
		checked["back"] = true
		_expect(v.model.cover.visible and not MatParts.parked(s, cover), "%s: the back cover goes back onto the 3D gadget" % device["id"])


func _touch(target: String, step: String) -> bool:
	if step == "clean":
		_scrub_closeup()
		return true
	if target.begins_with("screw_"):
		var id := target.trim_prefix("screw_")
		if step == "rescrew" and not v.seated.has(id):
			# Tap the screw where it's drawn in the dish.
			_tap(v._screw_park(id))
			return true
		var t := _bring(target)
		if t.is_empty():
			return false
		_twist(t["center"], step == "unscrew")
	elif target == "shell" or target.begins_with("lift_"):
		var t := _bring(target)
		if t.is_empty():
			return false
		var c: Vector2 = t["center"]
		_drag(c, c + (Vector2(0, -100) if step == "open_shell" else Vector2(0, 90)))
	elif target.begins_with("panel_"):
		var shell := _bring("shell")
		if shell.is_empty():
			return false
		var piece: Dictionary = MatParts.by_id(v.device, target.trim_prefix("panel_"))
		_drag(MatParts.rect_of(piece).get_center(), shell["center"])
	elif target.begins_with("grime_"):
		var t := _bring(target)
		if t.is_empty():
			return false
		var c: Vector2 = t["center"]
		_btn(c + Vector2(-24, 0), true)
		for i in 16:
			_move(c + Vector2(24 if i % 2 == 0 else -24, 0))
		_btn(c, false)
	elif target.begins_with("probe_"):
		var t := _bring(target)
		if t.is_empty():
			return false
		_tap(t["center"])
	elif target.begins_with("broken_"):
		var t := _bring(target)
		if t.is_empty():
			return false
		var c: Vector2 = t["center"]
		var bin: Vector2 = _c("tray", "discard")
		_drag(c, c + (bin - c).normalized() * 100.0)
	elif target.begins_with("good_"):
		var pid := target.trim_prefix("good_")
		var t := _bring("slot_for_%s" % pid)
		if t.is_empty():
			return false
		var index := 0
		var cell := Vector2.ZERO
		for part in v.device.get("parts", []):
			if str(part.get("id", "")) == pid:
				cell = _c("tray", "part0" if index == 0 else "part1")
			index += 1
		_drag(cell, t["center"])
	elif target == "sticker":
		var t := _bring("sticker_spot")
		if t.is_empty():
			return false
		if not v.sticker_loose:
			_drag(_c("tray", "sticker"), t["center"])
			_tick(0.2)
		_hold(t["center"], 0.9)
	elif target.begins_with("line_"):
		_trace_line(target)
	elif target == "power":
		var r: Rect2 = Reach.rect(L["power"])
		_hold(r.get_center(), 0.8)
	return true


func _trace_line(target: String) -> void:
	var RepairBoard = preload("res://scripts/repair_board.gd")
	var a := Vector2.ZERO
	var b := Vector2.ZERO
	var found := false
	for piece in RepairBoard.targets_for(v.device, L, v.session):
		if str(piece["id"]) == target:
			a = piece["a"]
			b = piece["b"]
			found = true
	if not found:
		return
	_btn(a, true)
	for k in 12:
		_move(a.lerp(b, float(k) / 11.0))
	_btn(b, false)


## Turns the gadget with real drags until the piece faces the camera, steering
## by the same arrow the guide shows the player.
func _bring(id: String) -> Dictionary:
	for i in 60:
		var t := Bench3D.find(v._targets(), id)
		if t.is_empty():
			return {}
		if t["visible"] and Bench3D.VIEW.grow(-float(t["radius"])).has_point(t["center"]):
			return t
		var dir: Vector2 = View3D.turn_direction(v.orient, t["normal"], t["local"])
		var start := Bench3D.VIEW.position + Vector2(24, 24)
		_btn(start, true)
		for k in 4:
			_move(start + dir * 10.0 * (k + 1))
		_btn(start + dir * 40.0, false)
		spins += 1
	return {}


func _select_tool(name: String) -> void:
	if name == "hand":
		if v.session.tool != "hand":
			_tap(_c("tools", v.session.tool))
		return
	if v.session.tool != name:
		_tap(_c("tools", name))


func _snapshot() -> String:
	var s = v.session
	return var_to_str([s.screws_out, s.screws_in, s.shell_open, s.shell_closed, s.panels_off, s.panels_back, s.grime_done, s.lines_done, s.tested,
		s.broken_out, s.installed, s.sticker_on, s.powered, v.seated, v.sticker_loose])


# ---------------------------------------------------------------- finger

func _btn(pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	v._gui_input(e)


func _move(pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	v._gui_input(e)


func _tick(seconds: float) -> void:
	for i in int(ceil(seconds / 0.05)):
		v._process(0.05)


func _tap(pos: Vector2) -> void:
	_btn(pos, true)
	_btn(pos, false)


func _hold(pos: Vector2, seconds: float) -> void:
	_btn(pos, true)
	_tick(seconds)
	_btn(pos, false)


func _scrub_closeup() -> void:
	var rect := CleanStage.PART
	var top := rect.position.y + 8.0
	var bot := rect.end.y - 8.0
	var left := rect.position.x + 8.0
	var right := rect.end.x - 8.0
	_btn(Vector2(left, top), true)
	for row in 8:
		var y := top + (bot - top) * float(row) / 7.0
		var from_x := left if row % 2 == 0 else right
		var to_x := right if row % 2 == 0 else left
		for k in 6:
			_move(Vector2(lerpf(from_x, to_x, float(k) / 5.0), y))
	_btn(Vector2(right, bot), false)


func _drag(a: Vector2, b: Vector2) -> void:
	_btn(a, true)
	for i in 13:
		_move(a.lerp(b, i / 12.0))
	_btn(b, false)


## Circles a finger around a screw: counterclockwise to loosen, clockwise to tighten.
func _twist(center: Vector2, loosen: bool = true) -> void:
	var r := 30.0
	_btn(center + Vector2(r, 0), true)
	for i in 20:
		var a := i * TAU / 16.0 * (-1.0 if loosen else 1.0)
		_move(center + Vector2(cos(a), sin(a)) * r)
	_btn(center + Vector2(r, 0), false)


func _c(group: String, key: String) -> Vector2:
	return Reach.rect(L[group][key]).get_center()


func _expect(ok: bool, message: String) -> void:
	if ok:
		print("PASS %s" % message)
	else:
		failures += 1
		print("FAIL %s" % message)
		push_error(message)
