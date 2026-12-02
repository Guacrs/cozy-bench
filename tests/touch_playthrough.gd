extends RefCounted

## Plays every gadget start to finish with synthetic touches: twists, drags,
## flicks, holds and scrubs sent through the repair screen's own input handler,
## exactly as a finger would. The hint only chooses which piece to touch next;
## the gesture itself is performed for real. A clean run must earn three stars.

const Reach = preload("res://scripts/reach.gd")
const RepairBoard = preload("res://scripts/repair_board.gd")
const CleanStage = preload("res://scripts/clean_stage.gd")
const TraceStage = preload("res://scripts/trace_stage.gd")
const MatParts = preload("res://scripts/mat_parts.gd")
const BarleyArt = preload("res://scripts/barley_art.gd")

var v
var L: Dictionary
var failures := 0
var log_lines: Array = []


func run(main: Node, devices: Array, layout: Dictionary) -> int:
	failures = 0
	L = layout
	var index := 0
	for device in devices:
		# Gadgets with a 3D model are played by touch_3d.gd on the 3D bench.
		if device.get("model", null) is Dictionary:
			continue
		main._open_device(device)
		v = main.repair
		# The repair screen's own layout: a painted gadget moves some spots.
		L = v.layout
		if v.arrival.visible:
			v._dismiss_arrival()
		v.intro.visible = false
		if index == 0:
			_quiet_and_lefty(device)
		var result := _play(device)
		var ok: bool = result == "ok" and v.session.is_complete() and v.session.slips == 0
		_expect(ok, "touch playthrough finishes %s (%s, slips %d)" % [device["id"], result, v.session.slips])
		_expect(v.session.stars() == 3, "touch playthrough earns three stars on %s" % device["id"])
		if ok:
			_after_power(device, index)
		index += 1
		v.celebrating = false
		v.overlay.visible = false
	_gentle_notes(main, devices)
	_clean_notes(main, devices)
	return failures


## The optional polish step: the first gadget is fully polished by touch, the
## next is finished untouched, the third leaves with Back, the rest skip.
## Every path must land on the thank-you card.
func _after_power(device: Dictionary, index: int) -> void:
	var id := str(device["id"])
	if v._celebrate_tween != null and v._celebrate_tween.is_valid():
		v._celebrate_tween.custom_step(3.0)
	_expect(v.offer.visible, "%s offers the optional polish after power-on" % id)
	var progress = v.get_node("/root/Progress")
	if index == 0:
		var coins_before: int = progress.coins
		v._start_polish()
		var pv = v.polish
		_expect(pv.visible, "the polish bench opens")
		for i in pv.smudges.size():
			var c: Vector2 = pv._smudge_center(i)
			_pbtn(pv, c + Vector2(-30, 0), true)
			for k in 16:
				_pmove(pv, c + Vector2(30 if k % 2 == 0 else -30, 0))
			_pbtn(pv, c, false)
		_expect(pv.clean_amount() >= 0.99, "wiping by touch cleans every fingerprint")
		_pbtn(pv, pv._swatch_rect(2).get_center(), true)
		_pbtn(pv, pv._swatch_rect(2).get_center(), false)
		var from: Vector2 = pv._sticker_rect(0).get_center()
		var to: Vector2 = pv.body.get_center() + Vector2(120, 40)
		_pbtn(pv, from, true)
		for k in 9:
			_pmove(pv, from.lerp(to, k / 8.0))
		_pbtn(pv, to, false)
		_expect(pv.paint == str(pv.paints[2]) and pv.stickers.size() == 1, "a paint swatch and a sticker go on by touch")
		pv.finish()
		_expect(pv.card.visible, "Done shows the before and after card")
		pv._close(true)
		var look: Dictionary = progress.look_for(id)
		_expect(look.get("paint", "") == str(pv.paints[2]) and look.get("stickers", []).size() == 1, "the polish look is saved with the gadget")
		_expect(progress.coins > coins_before, "a first polish pays a small coin bonus")
	elif index == 1:
		v._start_polish()
		v.polish.finish()
		_expect(not v.polish.visible, "Done with nothing changed finishes at once")
	elif index == 2:
		v._start_polish()
		v.go_back()
		_expect(not v.polish.visible, "Back leaves the polish bench without blocking")
	else:
		v._skip_polish()
	_expect(v.overlay.visible and not v.offer.visible, "%s reaches the thank-you card after the polish choice" % id)


func _pbtn(pv: Control, pos: Vector2, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	e.button_index = MOUSE_BUTTON_LEFT
	e.pressed = pressed
	e.position = pos
	pv._gui_input(e)


func _pmove(pv: Control, pos: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	e.position = pos
	pv._gui_input(e)


## The card stays quiet until the player pauses, and a screw only loosens
## counterclockwise: the wrong way changes nothing and gives a gentle reminder.
func _quiet_and_lefty(device: Dictionary) -> void:
	var s = v.session
	if str(device.get("id", "")) == "barley_brick":
		_expect(v.barley_side == "face", "the barley brick arrives face up")
		_tap(Vector2(640, 200))
		_tick(0.05)
		_expect(v.barley_side == "back", "touching the bench turns the barley brick face down at once")
	_expect(not v._guide_on(), "the card stays quiet while the player is busy")
	_tick(7.0)
	_expect(v._guide_on(), "after a pause, words and a pointer show up")
	var id := str(device["screws"][0])
	_tap(_c("tools", s.screw_head(id)))
	_twist(_screw_home(id), false)
	_twist(_screw_home(id), false)
	_expect(not s.screws_out[id] and float(v.twist.get(id, 0.0)) == 0.0 and s.slips == 0, "turning a screw clockwise doesn't loosen it and costs nothing")
	_expect(v.toast_text.begins_with("Lefty-loosey"), "turning the wrong way gently says lefty-loosey (%s)" % v.toast_text)
	_twist(_screw_home(id), true)
	_expect(s.screws_out[id], "turning it counterclockwise loosens it")
	_tap(_c("tools", s.screw_head(id)))


## Reaching for a later step gives a kind note and never costs a slip.
func _gentle_notes(main: Node, devices: Array) -> void:
	var layered: Dictionary = {}
	for device in devices:
		if device.get("model", null) is Dictionary:
			continue
		if device.get("battery", null) is Dictionary and device.get("parts", []).any(func(p): return bool(p.get("keyed", false))):
			layered = device
	if layered.is_empty():
		for device in devices:
			if device.get("battery", null) is Dictionary:
				layered = device
	_expect(not layered.is_empty(), "some gadget has a battery to test reassembly order with")
	if layered.is_empty():
		return
	main._open_device(layered)
	v = main.repair
	v._dismiss_arrival()
	v.intro.visible = false
	var s = v.session
	var guard := 0
	while s.current_step() != "battery_in" and guard < 200:
		guard += 1
		RepairBoard.apply_hint(s)
	_tap(_r("shell").get_center())
	_expect(s.slips == 0 and not v.toast_text.is_empty(), "tapping the lid before the battery is back gives a gentle note (%s)" % v.toast_text)
	_expect(not s.shell_closed, "the lid stays open until the battery is back")
	_tap(_r("power").get_center())
	_expect(s.slips == 0, "pressing power early costs nothing")


func _play(device: Dictionary) -> String:
	var s = v.session
	var guard := 0
	while not s.is_complete():
		guard += 1
		if guard > 200:
			return "ran out of moves at %s" % s.current_step()
		var hint: Dictionary = s.hint()
		var target := str(hint.get("target", ""))
		var need := str(hint.get("tool", "hand"))
		if need != "hand" and s.tool != need:
			_tap(_c("tools", need))
		var before := _snapshot()
		var step_now := str(s.current_step())
		var moving := ""
		if str(device.get("id", "")) == "barley_brick" and step_now in ["open_shell", "close_shell"]:
			var piece: Dictionary = MatParts.next_panel(s) if step_now == "open_shell" else MatParts.next_return(s)
			moving = str(piece.get("id", ""))
			# Out of the hint's order on purpose: the door before the story card.
			var early := step_now == "open_shell" and not bool(s.panels_off.get("cartridge", true)) and not bool(s.panels_off.get("battery_door", true))
			if early:
				target = "lift_battery_door"
				moving = "battery_door"
		_touch(target, step_now)
		if moving == "battery_door" and step_now == "open_shell":
			_expect(bool(s.panels_off["battery_door"]) and not bool(s.panels_off["cartridge"]), "a finger can take the battery door off before the story card")
		if moving != "":
			var f: Dictionary = v.flyers.get("piece_%s" % moving, {})
			var seat := BarleyArt.piece_home(moving)
			var end: Vector2 = f.get("from" if step_now == "open_shell" else "to", Vector2.INF)
			_expect(end.distance_to(seat) < 1.0, "barley %s %s its own seat in the console" % [moving, "leaves from" if step_now == "open_shell" else "goes back into"])
		# Let any flight animation settle so the next piece is drawn where it lives.
		_tick(0.5)
		if _snapshot() == before:
			return "touching %s at %s changed nothing" % [target, s.current_step()]
	if str(device.get("id", "")) == "barley_brick":
		_expect(v.barley_side == "face", "the barley brick is face up again once it powers on")
	return "ok"


func _touch(target: String, step: String) -> void:
	var rect := _target_rect(target)
	var c := rect.get_center()
	if target.begins_with("screw_"):
		var id := target.trim_prefix("screw_")
		if step == "rescrew":
			# The screw rests on its own mat spot, which a painted gadget may
			# move off the shared dish layout.
			var parked: Dictionary = MatParts.find(v.device, "screw", id)
			var spot := MatParts.rect_of(parked) if not parked.is_empty() else Reach.rect(L["screw_dish"][id])
			_tap(spot.get_center())
		_twist(_screw_home(id), step == "unscrew")
	elif target == "face":
		if step == "face_off":
			_btn(c, true)
			_tick(0.5)
			_drag_to(c, c + Vector2(0, -110))
		else:
			_drag(c, _r("face").get_center())
	elif target == "shell" or target.begins_with("lift_"):
		_drag(c, c + (Vector2(0, -100) if step == "open_shell" else Vector2(0, 90)))
	elif target.begins_with("panel_"):
		_drag(c, _body_drop())
	elif target == "battery":
		if step == "battery_out":
			_drag(c, c + Vector2(110, 0))
		else:
			_drag(c, _r("battery").get_center())
	elif target == "shield":
		if step == "lift_shield":
			_drag(c, c + Vector2(110, 0))
		else:
			_drag(c, _r("shield").get_center())
	elif target.begins_with("ribbon_"):
		if step == "unclip_ribbons":
			_drag(c, c + Vector2(0, -60))
		else:
			_tap(c)
	elif step == "clean" or target.begins_with("grime_"):
		_scrub_closeup()
	elif target.begins_with("line_"):
		_trace_line(target)
	elif target.begins_with("probe_") or target.begins_with("turn_"):
		_tap(c)
	elif target.begins_with("seat_"):
		_hold(c, 0.7)
	elif target.begins_with("broken_"):
		var bin: Vector2 = _c("tray", "discard")
		_drag(c, c + (bin - c).normalized() * 100)
	elif target.begins_with("good_"):
		var part_id := target.trim_prefix("good_")
		_drag(c, _c("slots", v.session.part_slot(part_id)))
	elif target.begins_with("joint_"):
		_hold(c, 1.6)
	elif target == "sticker":
		var spot := _c("slots", "slot_sticker")
		_drag(c, spot)
		_hold(spot, 0.9)
	elif target == "power":
		_hold(c, 0.8)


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


func _trace_line(target: String) -> void:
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


func _clean_notes(main: Node, devices: Array) -> void:
	var sample: Dictionary = {}
	var soldered: Dictionary = {}
	for device in devices:
		if device.get("model", null) is Dictionary:
			continue
		if sample.is_empty():
			sample = device
		if soldered.is_empty() and not device.get("solder", []).is_empty():
			soldered = device
	if sample.is_empty():
		return
	main._open_device(sample)
	v = main.repair
	if v.arrival.visible:
		v._dismiss_arrival()
	var s = v.session
	while s.current_step() != "clean" and not s.is_complete():
		RepairBoard.apply_hint(s)
	var need: String = s.tool_for_step()
	var wrong := "spray" if need == "sponge" else "sponge"
	_tap(_c("tools", wrong))
	var before: Dictionary = s.grime_done.duplicate()
	_btn(CleanStage.PART.get_center(), true)
	_move(CleanStage.PART.get_center() + Vector2(120, 0))
	_btn(CleanStage.PART.get_center(), false)
	_expect(s.grime_done == before and s.slips == 0, "the wrong cleaner only leaves a note")
	_expect(v.toast_text.find("wants") >= 0, "the note names the cleaner the piece wants (%s)" % v.toast_text)
	if soldered.is_empty():
		return
	main._open_device(soldered)
	v = main.repair
	if v.arrival.visible:
		v._dismiss_arrival()
	s = v.session
	while s.current_step() != "solder" and not s.is_complete():
		RepairBoard.apply_hint(s)
	var slips: int = s.slips
	# The iron waits on its stand: touching the board picks it up, no slip.
	if s.tool == "iron":
		s.pick_tool("hand")
	_btn(Vector2(360, 600), true)
	_btn(Vector2(360, 600), false)
	_expect(s.tool == "iron" and s.slips == slips, "touching the board picks up the iron with no slip")
	_tap(TraceStage.SKIP.get_center())
	_expect(s.current_step() != "solder" and s.slips == slips, "Skip finishes the board for free and nothing blocks it")


func _target_rect(target: String) -> Rect2:
	for t in RepairBoard.targets_for(v.device, L, v.session):
		if str(t["id"]) == target:
			return t["rect"]
	return Rect2()


func _snapshot() -> String:
	var s = v.session
	return var_to_str([s.screws_out, s.screws_in, s.shell_open, s.shell_closed, s.panels_off, s.panels_back, s.grime_done, s.lines_done, s.tested,
		s.broken_out, s.installed, s.loose, s.joints, s.face_out, s.face_in, s.battery_out, s.battery_in,
		s.ribbons_open, s.ribbons_shut, s.shield_off, s.shield_back, s.sticker_on, s.powered, v.seated, v.sticker_loose])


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
	var steps := int(ceil(seconds / 0.05))
	for i in steps:
		v._process(0.05)


func _tap(pos: Vector2) -> void:
	_btn(pos, true)
	_btn(pos, false)


func _hold(pos: Vector2, seconds: float) -> void:
	_btn(pos, true)
	_tick(seconds)
	_btn(pos, false)


func _drag(a: Vector2, b: Vector2) -> void:
	_btn(a, true)
	_drag_to(a, b)


func _drag_to(a: Vector2, b: Vector2) -> void:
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


func _screw_home(id: String) -> Vector2:
	if str(v.device.get("id", "")) == "barley_brick":
		return BarleyArt.screw_rect(id).get_center()
	return _c("screws", id)


func _body_drop() -> Vector2:
	if str(v.device.get("id", "")) == "barley_brick":
		return BarleyArt.CONSOLE.get_center()
	return _r("device_body").get_center()


func _r(key: String) -> Rect2:
	return Reach.rect(L[key])


func _c(group: String, key: String) -> Vector2:
	return Reach.rect(L[group][key]).get_center()


func _expect(ok: bool, message: String) -> void:
	if ok:
		print("PASS %s" % message)
	else:
		failures += 1
		print("FAIL %s" % message)
		push_error(message)
