extends RefCounted

## Turns a device plus the shared layout into the hit targets for one step.
## The repair screen and the headless tests both go through this.

const Reach = preload("res://scripts/reach.gd")
const CleanStage = preload("res://scripts/clean_stage.gd")
const TraceStage = preload("res://scripts/trace_stage.gd")
const PART_SLOTS := ["slot_a", "slot_b"]
const STICKER_SLOT := "slot_sticker"
const KINDS := ["handheld", "headset", "capture", "mic", "stick", "gamepad", "keypad", "speaker"]
const HEADS := ["phillips", "torx"]
const RACK := ["phillips", "torx", "pry", "probe", "iron", "suction"]
const FACE_STYLES := ["screen", "buttons"]


static func targets_for(device: Dictionary, layout: Dictionary, session) -> Array:
	var step := str(session.current_step())
	var out: Array = []
	match step:
		"unscrew":
			for id in device.get("screws", []):
				var screw_id := str(id)
				if not session.screws_out.get(screw_id, false):
					out.append(_target("screw_%s" % screw_id, layout["screws"][screw_id]))
		"face_off":
			out.append(_target("face", layout["face"]))
		"open_shell", "close_shell":
			out.append(_target("shell", layout["shell"]))
		"battery_out":
			out.append(_target("battery", layout["battery"]))
		"battery_in":
			out.append(_target("battery", layout["tray"]["battery"]))
		"unclip_ribbons", "clip_ribbons":
			var flags: Dictionary = session.ribbons_open if step == "unclip_ribbons" else session.ribbons_shut
			for id in device.get("ribbons", []):
				if not flags.get(str(id), false):
					out.append(_target("ribbon_%s" % str(id), layout["ribbons"][str(id)]))
		"lift_shield":
			out.append(_target("shield", layout["shield"]))
		"shield_on":
			out.append(_target("shield", layout["shield_park"]))
		"clean":
			if not session.clean_parts().is_empty():
				var piece_id := str(session.next_clean_id())
				if piece_id != "":
					out.append({"id": "grime_%s" % piece_id, "rect": CleanStage.PART})
			else:
				for id in device.get("grime", []):
					var grime_id := str(id)
					if not session.grime_done.get(grime_id, false):
						out.append(_target("grime_%s" % grime_id, layout["grime"][grime_id]))
		"diagnose":
			for slot in session.sockets():
				if not session.tested.get(slot, false):
					out.append(_target("probe_%s" % slot, layout["slots"][slot]))
		"swap_parts":
			var index := 0
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				var slot := str(part.get("slot", ""))
				if not session.broken_out.get(part_id, false):
					out.append(_target("broken_%s" % part_id, layout["slots"][slot]))
				elif session.loose.has(part_id):
					var verb := "turn" if int(session.loose[part_id]) != 0 else "seat"
					out.append(_target("%s_%s" % [verb, part_id], layout["slots"][slot]))
				elif not session.installed.get(part_id, false):
					out.append(_target("good_%s" % part_id, layout["tray"][tray_key(index)]))
				index += 1
		"solder":
			if session.has_traces():
				var lines: Array = session.trace_lines()
				for index in lines.size():
					if session.lines_done.get(str(index), false):
						continue
					var a: Vector2 = session.trace_joint(str(lines[index][0]))
					var b: Vector2 = session.trace_joint(str(lines[index][1]))
					var rect := Rect2(a, Vector2.ZERO).expand(b).grow(36.0)
					out.append({"id": "line_%d" % index, "rect": rect, "a": a, "b": b})
					break
			else:
				for id in device.get("solder", []):
					if not session.joints.get(str(id), false):
						out.append(_target("joint_%s" % str(id), layout["joints"][str(id)]))
		"place_sticker":
			if session.has_sticker() and not session.sticker_on:
				out.append(_target("sticker", layout["tray"]["sticker"]))
		"rescrew":
			for id in device.get("screws", []):
				var screw_id := str(id)
				if not session.screws_in.get(screw_id, false):
					out.append(_target("screw_%s" % screw_id, layout["screw_dish"][screw_id]))
		"face_on":
			out.append(_target("face", layout["tray"]["face"]))
		"power_on":
			out.append(_target("power", layout["power"]))
	return out


static func tray_key(index: int) -> String:
	return "part0" if index == 0 else "part1"


## Where a step's pieces live on the bench, whether or not that step is active.
## The repair screen uses this to give a gentle note when the player reaches
## for something that comes later (or earlier) in the order.
static func rects_for_step(device: Dictionary, layout: Dictionary, step: String) -> Array:
	var out: Array = []
	match step:
		"unscrew", "rescrew":
			for id in device.get("screws", []):
				out.append(Reach.rect(layout["screws"][str(id)]))
		"face_off", "face_on":
			if device.get("face", null) is Dictionary:
				out.append(Reach.rect(layout["face"]))
		"open_shell", "close_shell":
			out.append(Reach.rect(layout["shell"]))
		"battery_out", "battery_in":
			if device.get("battery", null) is Dictionary:
				out.append(Reach.rect(layout["battery"]))
		"unclip_ribbons", "clip_ribbons":
			for id in device.get("ribbons", []):
				out.append(Reach.rect(layout["ribbons"][str(id)]))
		"lift_shield", "shield_on":
			if bool(device.get("shield", false)):
				out.append(Reach.rect(layout["shield"]))
		"solder":
			for id in device.get("solder", []):
				out.append(Reach.rect(layout["joints"][str(id)]))
		"power_on":
			out.append(Reach.rect(layout["power"]))
	return out


static func apply(session, target_id: String) -> bool:
	var step := str(session.current_step())
	if target_id.begins_with("screw_"):
		var screw_id := target_id.trim_prefix("screw_")
		if step == "unscrew":
			return session.unscrew(screw_id)
		return session.rescrew(screw_id)
	if target_id == "shell":
		if step == "open_shell":
			return session.open_shell()
		return session.close_shell()
	if target_id == "face":
		if step == "face_off":
			return session.remove_face()
		return session.place_face()
	if target_id == "battery":
		if step == "battery_out":
			return session.remove_battery()
		return session.insert_battery()
	if target_id.begins_with("ribbon_"):
		var ribbon_id := target_id.trim_prefix("ribbon_")
		if step == "unclip_ribbons":
			return session.unclip(ribbon_id)
		return session.clip(ribbon_id)
	if target_id == "shield":
		if step == "lift_shield":
			return session.lift_shield()
		return session.place_shield()
	if target_id.begins_with("grime_"):
		return session.clean(target_id.trim_prefix("grime_"))
	if target_id.begins_with("probe_"):
		return not str(session.probe(target_id.trim_prefix("probe_"))).is_empty()
	if target_id.begins_with("broken_"):
		return session.remove_broken(target_id.trim_prefix("broken_"))
	if target_id.begins_with("good_"):
		var part_id := target_id.trim_prefix("good_")
		return session.place_good(part_id, session.part_slot(part_id))
	if target_id.begins_with("turn_"):
		return session.rotate_part(target_id.trim_prefix("turn_"))
	if target_id.begins_with("seat_"):
		return session.seat_part(target_id.trim_prefix("seat_"))
	if target_id.begins_with("line_"):
		return session.finish_line(int(target_id.trim_prefix("line_")))
	if target_id.begins_with("joint_"):
		return session.solder(target_id.trim_prefix("joint_"))
	if target_id == "sticker":
		return session.place_sticker(session.sticker_slot())
	if target_id == "power":
		return session.power_on()
	return false


## Picks the tool the hint asks for, then acts on the hinted target.
## The headless tests and the hint playback both use this.
static func apply_hint(session) -> bool:
	var hint: Dictionary = session.hint()
	session.pick_tool(str(hint.get("tool", "hand")))
	return apply(session, str(hint.get("target", "")))


static func validate(device: Dictionary, layout: Dictionary) -> PackedStringArray:
	var errors := PackedStringArray()
	var playfield := Reach.rect(layout["playfield"])
	var min_side := float(layout["min_hit"])
	var clear_top := float(layout["ui_clear_top"])
	var id := str(device.get("id", ""))
	if id.is_empty() or str(device.get("name", "")).is_empty():
		errors.append("device needs an id and a name")
	if str(device.get("flavor", "")).is_empty():
		errors.append("%s needs flavor text" % id)
	if not KINDS.has(str(device.get("kind", ""))):
		errors.append("%s kind is not drawable" % id)
	if device.has("steps"):
		errors.append("%s must use the shared action set, not its own steps" % id)

	var screws: Array = device.get("screws", [])
	var grime: Array = device.get("grime", [])
	var parts: Array = device.get("parts", [])
	if screws.is_empty():
		errors.append("%s unscrew step has no screws" % id)
	if grime.is_empty():
		errors.append("%s clean step has no grime" % id)
	if parts.is_empty() or parts.size() > 2:
		errors.append("%s swap step needs 1 or 2 parts" % id)

	if not HEADS.has(str(device.get("screw_head", "phillips"))):
		errors.append("%s screw_head must be phillips or torx" % id)
	var heads: Dictionary = device.get("screw_heads", {})
	for key in heads.keys():
		if not screws.has(key):
			errors.append("%s screw_heads names %s, which is not one of its screws" % [id, key])
		if not HEADS.has(str(heads[key])):
			errors.append("%s screw %s head must be phillips or torx" % [id, key])
	var healthy = device.get("healthy", null)
	if healthy != null:
		if not (healthy is Dictionary) or str(healthy.get("id", "")).is_empty() or str(healthy.get("name", "")).is_empty():
			errors.append("%s healthy part needs an id and a name" % id)
		elif not PART_SLOTS.has(str(healthy.get("slot", ""))):
			errors.append("%s healthy part must sit in slot_a or slot_b" % id)
		else:
			for part in parts:
				if str(part.get("slot", "")) == str(healthy.get("slot", "")):
					errors.append("%s healthy part shares a socket with a broken one" % id)
	_check_story(errors, device, id)
	_check_clean_parts(errors, device, id)
	_check_traces(errors, device, playfield, min_side, clear_top, id)
	_check_layers(errors, device, layout, playfield, min_side, clear_top, id)
	_check_rack(errors, layout, playfield, min_side, clear_top, id)

	var screw_rects: Array = []
	for screw_id in screws:
		var key := str(screw_id)
		if not layout["screws"].has(key) or not layout["screw_dish"].has(key):
			errors.append("%s screw %s is missing a bench hit area" % [id, key])
			continue
		screw_rects.append(Reach.rect(layout["screws"][key]))
		_check_rect(errors, Reach.rect(layout["screws"][key]), playfield, min_side, clear_top, "%s screw %s" % [id, key])
		_check_rect(errors, Reach.rect(layout["screw_dish"][key]), playfield, min_side, clear_top, "%s dish %s" % [id, key])
	_check_separated(errors, screw_rects, "%s screws" % id)

	var dish_rects: Array = []
	for screw_id in screws:
		var key := str(screw_id)
		if layout["screw_dish"].has(key):
			dish_rects.append(Reach.rect(layout["screw_dish"][key]))
	_check_separated(errors, dish_rects, "%s screw dish" % id)

	var grime_rects: Array = []
	for grime_id in grime:
		var key := str(grime_id)
		if not layout["grime"].has(key):
			errors.append("%s grime %s has no hit area" % [id, key])
			continue
		var grime_rect := Reach.rect(layout["grime"][key])
		grime_rects.append(grime_rect)
		_check_rect(errors, grime_rect, playfield, min_side, clear_top, "%s grime %s" % [id, key])
	_check_separated(errors, grime_rects, "%s grime" % id)

	_check_rect(errors, Reach.rect(layout["shell"]), playfield, min_side, clear_top, "%s shell" % id)
	_check_rect(errors, Reach.rect(layout["power"]), playfield, min_side, clear_top, "%s power" % id)
	_check_rect(errors, Reach.rect(layout["tray"]["discard"]), playfield, min_side, clear_top, "%s discard bin" % id)

	var seen := {}
	var slot_rects: Array = []
	var tray_rects: Array = [Reach.rect(layout["tray"]["discard"])]
	var index := 0
	for part in parts:
		var part_id := str(part.get("id", ""))
		var slot_name := str(part.get("slot", ""))
		if part_id.is_empty() or str(part.get("name", "")).is_empty():
			errors.append("%s has a part with no id or name" % id)
		if seen.has(part_id):
			errors.append("%s part %s is duplicated" % [id, part_id])
		seen[part_id] = true
		if not PART_SLOTS.has(slot_name) or not layout["slots"].has(slot_name):
			errors.append("%s part %s slot is not a bench slot" % [id, part_id])
		else:
			var slot_rect := Reach.rect(layout["slots"][slot_name])
			slot_rects.append(slot_rect)
			_check_rect(errors, slot_rect, playfield, min_side, clear_top, "%s slot %s" % [id, slot_name])
		var cell := tray_key(index)
		if not layout["tray"].has(cell):
			errors.append("%s is missing tray cell %s" % [id, cell])
		else:
			var tray_rect := Reach.rect(layout["tray"][cell])
			tray_rects.append(tray_rect)
			_check_rect(errors, tray_rect, playfield, min_side, clear_top, "%s tray %s" % [id, part_id])
		index += 1
	_check_separated(errors, slot_rects, "%s part slots" % id)

	var sticker = device.get("sticker", null)
	if sticker != null:
		if not (sticker is Dictionary):
			errors.append("%s sticker is not an object" % id)
		else:
			var sticker_slot := str(sticker.get("slot", ""))
			if str(sticker.get("id", "")).is_empty() or str(sticker.get("name", "")).is_empty():
				errors.append("%s sticker needs an id and a name" % id)
			if sticker_slot != STICKER_SLOT:
				errors.append("%s sticker must use only %s" % [id, STICKER_SLOT])
			elif layout["slots"].has(sticker_slot):
				var sticker_rect: Rect2 = Reach.rect(layout["slots"][sticker_slot])
				_check_rect(errors, sticker_rect, playfield, min_side, clear_top, "%s sticker slot" % id)
			var tray_rect: Rect2 = Reach.rect(layout["tray"]["sticker"])
			tray_rects.append(tray_rect)
			_check_rect(errors, tray_rect, playfield, min_side, clear_top, "%s sticker tray" % id)
	_check_separated(errors, tray_rects, "%s tray" % id)
	return errors


## The optional layers: cracked glass, battery, ribbon latches, shield, solder
## joints and keyed parts. Each must point at real bench spots, be big enough to
## touch, and never overlap another target that is live at the same time.
static func _check_layers(errors: PackedStringArray, device: Dictionary, layout: Dictionary, playfield: Rect2, min_side: float, clear_top: float, id: String) -> void:
	var face = device.get("face", null)
	if face != null:
		if not (face is Dictionary) or str(face.get("id", "")).is_empty() or str(face.get("name", "")).is_empty():
			errors.append("%s face needs an id and a name" % id)
		elif not FACE_STYLES.has(str(face.get("style", "screen"))):
			errors.append("%s face style must be screen or buttons" % id)
		_check_rect(errors, Reach.rect(layout["face"]), playfield, min_side, clear_top, "%s face" % id)
		_check_rect(errors, Reach.rect(layout["tray"]["face"]), playfield, min_side, clear_top, "%s face tray" % id)
	var battery = device.get("battery", null)
	if battery != null:
		if not (battery is Dictionary) or str(battery.get("id", "")).is_empty() or str(battery.get("name", "")).is_empty():
			errors.append("%s battery needs an id and a name" % id)
		_check_rect(errors, Reach.rect(layout["battery"]), playfield, min_side, clear_top, "%s battery bay" % id)
		_check_rect(errors, Reach.rect(layout["tray"]["battery"]), playfield, min_side, clear_top, "%s battery tray" % id)
	var ribbon_rects: Array = []
	var ribbons: Array = device.get("ribbons", [])
	if ribbons.size() > 2:
		errors.append("%s has more than two ribbon latches" % id)
	for ribbon in ribbons:
		if not layout["ribbons"].has(str(ribbon)):
			errors.append("%s ribbon %s has no latch spot" % [id, ribbon])
			continue
		var r := Reach.rect(layout["ribbons"][str(ribbon)])
		ribbon_rects.append(r)
		_check_rect(errors, r, playfield, min_side, clear_top, "%s ribbon %s" % [id, ribbon])
	_check_separated(errors, ribbon_rects, "%s ribbon latches" % id)
	if device.has("shield") and not (device["shield"] is bool):
		errors.append("%s shield must be true or false" % id)
	if bool(device.get("shield", false)):
		_check_rect(errors, Reach.rect(layout["shield"]), playfield, min_side, clear_top, "%s shield" % id)
		_check_rect(errors, Reach.rect(layout["shield_park"]), playfield, min_side, clear_top, "%s shield rest" % id)
		if Reach.overlap_area(Reach.rect(layout["shield_park"]), Reach.rect(layout["device_body"])) > 1.0:
			errors.append("%s shield rest sits on the gadget" % id)
	var joint_rects: Array = []
	for joint in device.get("solder", []):
		if not layout["joints"].has(str(joint)):
			errors.append("%s solder joint %s has no spot" % [id, joint])
			continue
		var r := Reach.rect(layout["joints"][str(joint)])
		joint_rects.append(r)
		_check_rect(errors, r, playfield, min_side, clear_top, "%s joint %s" % [id, joint])
	_check_separated(errors, joint_rects, "%s solder joints" % id)
	for part in device.get("parts", []):
		if part.has("keyed") and not (part["keyed"] is bool):
			errors.append("%s part %s keyed must be true or false" % [id, part.get("id", "")])
	var cells: Array = []
	for key in ["part0", "part1", "face", "battery", "sticker", "discard"]:
		if not layout["tray"].has(key):
			errors.append("tray is missing its %s cell" % key)
		else:
			cells.append(Reach.rect(layout["tray"][key]))
	_check_separated(errors, cells, "%s organizer cells" % id)


const CLEAN_TOOLS := ["sponge", "spray"]
const SPONGE_SHAPES := ["shell", "panel"]
const SPRAY_SHAPES := ["glass", "lens"]


static func _check_clean_parts(errors: PackedStringArray, device: Dictionary, id: String) -> void:
	var pieces = device.get("clean_parts", null)
	if not (pieces is Array) or pieces.size() < 2 or pieces.size() > 6:
		errors.append("%s needs 2 to 6 clean_parts" % id)
		return
	var seen := {}
	for part in pieces:
		if not (part is Dictionary):
			errors.append("%s has a clean part that is not an object" % id)
			continue
		var piece_id := str(part.get("id", ""))
		if piece_id.is_empty() or str(part.get("name", "")).is_empty():
			errors.append("%s clean part needs an id and a name" % id)
		if seen.has(piece_id):
			errors.append("%s clean part %s is duplicated" % [id, piece_id])
		seen[piece_id] = true
		var tool := str(part.get("tool", ""))
		var shape := str(part.get("shape", ""))
		if not CLEAN_TOOLS.has(tool):
			errors.append("%s clean part %s tool must be sponge or spray" % [id, piece_id])
		elif tool == "sponge" and not SPONGE_SHAPES.has(shape):
			errors.append("%s clean part %s is a shell or panel, so it wants the sponge" % [id, piece_id])
		elif tool == "spray" and not SPRAY_SHAPES.has(shape):
			errors.append("%s clean part %s is glass or a lens, so it wants the spray" % [id, piece_id])
		if not Color.html_is_valid(str(part.get("clean", ""))):
			errors.append("%s clean part %s needs a clean color" % [id, piece_id])


static func _check_traces(errors: PackedStringArray, device: Dictionary, playfield: Rect2, min_side: float, clear_top: float, id: String) -> void:
	var solder: Array = device.get("solder", [])
	var spec = device.get("traces", null)
	if solder.is_empty():
		if spec is Dictionary and not spec.get("lines", []).is_empty():
			errors.append("%s has trace lines but no solder step" % id)
		return
	if not (spec is Dictionary):
		errors.append("%s solder step needs a trace layout" % id)
		return
	var joints = spec.get("joints", null)
	var lines = spec.get("lines", null)
	if not (joints is Dictionary) or joints.size() < 2:
		errors.append("%s trace needs at least two joints" % id)
		return
	if not (lines is Array) or lines.is_empty():
		errors.append("%s trace needs lines to drag" % id)
		return
	var points: Array = []
	for joint_id in joints.keys():
		var raw = joints[joint_id]
		if not (raw is Array) or raw.size() < 2:
			errors.append("%s joint %s needs an x and a y" % [id, joint_id])
			continue
		var at := Vector2(float(raw[0]), float(raw[1]))
		var pad := TraceStage.joint_pad(at)
		_check_rect(errors, pad, playfield, min_side, clear_top, "%s joint %s" % [id, joint_id])
		for other in points:
			if at.distance_to(other) < min_side:
				errors.append("%s joints are closer than %d px" % [id, int(min_side)])
				break
		points.append(at)
	for line in lines:
		if not (line is Array) or line.size() != 2:
			errors.append("%s has a trace line that does not join two joints" % id)
			continue
		var a_id := str(line[0])
		var b_id := str(line[1])
		if a_id == b_id or not joints.has(a_id) or not joints.has(b_id):
			errors.append("%s trace line %s-%s is not traceable" % [id, a_id, b_id])
			continue
		var a: Array = joints[a_id]
		var b: Array = joints[b_id]
		var length := Vector2(float(a[0]), float(a[1])).distance_to(Vector2(float(b[0]), float(b[1])))
		if length < min_side:
			errors.append("%s trace line %s-%s is shorter than %d px, so it is not traceable" % [id, a_id, b_id, int(min_side)])


## Story text lives in the device JSON. Notes stay short and cozy: 1 to 3 lines,
## nothing sad or scary, and every gadget has an owner, a problem and a thank-you.
const STORY_PLACES := ["room", "bus", "studio", "cafe", "porch", "garden"]
const STORY_TIMES := ["day", "dusk", "night"]
const STORY_FX := ["sparkles", "rain", "hearts", "notes", "stars", "leaves"]
const GLOOMY := [
	"sad", "cry", "cried", "tears", "die", "died", "death", "dead", "funeral", "scary", "scared",
	"afraid", "fear", "ghost", "monster", "nightmare", "blood", "kill", "hate", "angry", "lonely",
	"hospital", "sick", "lost", "grief", "miss him", "miss her", "passed away", "hurt",
]


static func _check_story(errors: PackedStringArray, device: Dictionary, id: String) -> void:
	var owner = device.get("owner", null)
	if not (owner is Dictionary):
		errors.append("%s needs an owner with a note" % id)
		return
	for key in ["name", "note", "problem", "thanks"]:
		if str(owner.get(key, "")).strip_edges().is_empty():
			errors.append("%s owner needs %s text" % [id, key])
	var note := str(owner.get("note", ""))
	var lines := note.split("\n", false).size()
	if lines < 1 or lines > 3:
		errors.append("%s owner note should be 1 to 3 lines, found %d" % [id, lines])
	for key in ["note", "problem", "thanks"]:
		var text := str(owner.get(key, ""))
		if text.length() > 140 * (3 if key == "note" else 1):
			errors.append("%s owner %s is too long for the card" % [id, key])
		var words := " " + text.to_lower().replace(".", " ").replace(",", " ").replace("!", " ").replace("?", " ") + " "
		for gloomy in GLOOMY:
			if words.find(" %s " % gloomy) >= 0:
				errors.append("%s owner %s uses '%s'; keep stories cozy" % [id, key, gloomy])
	if not Color.html_is_valid(str(owner.get("color", ""))):
		errors.append("%s owner color is not a hex color" % id)
	var scene = owner.get("scene", null)
	if not (scene is Dictionary):
		errors.append("%s owner needs a thank-you scene" % id)
		return
	if not STORY_PLACES.has(str(scene.get("place", ""))):
		errors.append("%s scene place must be one of %s" % [id, ", ".join(STORY_PLACES)])
	if not STORY_TIMES.has(str(scene.get("time", ""))):
		errors.append("%s scene time must be day, dusk or night" % id)
	if not STORY_FX.has(str(scene.get("fx", ""))):
		errors.append("%s scene fx must be one of %s" % [id, ", ".join(STORY_FX)])


## The tool rack is touchable at every step, so it must never sit on top of any target.
static func _check_rack(errors: PackedStringArray, layout: Dictionary, playfield: Rect2, min_side: float, clear_top: float, id: String) -> void:
	if not layout.has("tools"):
		errors.append("layout has no tool rack")
		return
	var others: Array = [Reach.rect(layout["shell"]), Reach.rect(layout["power"])]
	for single in ["face", "battery", "shield", "shield_park"]:
		if layout.has(single):
			others.append(Reach.rect(layout[single]))
	for group in ["screws", "screw_dish", "grime", "slots", "tray", "ribbons", "joints"]:
		if not layout.has(group):
			continue
		for key in layout[group].keys():
			others.append(Reach.rect(layout[group][key]))
	var rack_rects: Array = []
	for name in RACK:
		if not layout["tools"].has(name):
			errors.append("tool rack is missing %s" % name)
			continue
		var r := Reach.rect(layout["tools"][name])
		rack_rects.append(r)
		_check_rect(errors, r, playfield, min_side, clear_top, "%s tool %s" % [id, name])
		for other in others:
			if Reach.overlap_area(r, other) > 1.0:
				errors.append("%s tool %s covers a repair target" % [id, name])
				break
	_check_separated(errors, rack_rects, "%s tool rack" % id)


static func _target(id: String, raw: Dictionary) -> Dictionary:
	return {"id": id, "rect": Reach.rect(raw)}


static func _check_rect(errors: PackedStringArray, r: Rect2, playfield: Rect2, min_side: float, clear_top: float, label: String) -> void:
	if not Reach.inside(r, playfield):
		errors.append("%s sits outside the playfield" % label)
	if not Reach.big_enough(r, min_side):
		errors.append("%s hit area is smaller than %d px" % [label, int(min_side)])
	if r.position.y < clear_top:
		errors.append("%s is tucked under the top bar" % label)


static func _check_separated(errors: PackedStringArray, rects: Array, label: String) -> void:
	for i in rects.size():
		for j in range(i + 1, rects.size()):
			if Reach.overlap_area(rects[i], rects[j]) > 1.0:
				errors.append("%s hit areas overlap, so one can hide another" % label)
				return
