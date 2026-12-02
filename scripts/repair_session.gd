extends RefCounted

## Data-driven repair. Every device walks the same step list; steps a gadget
## has no data for (no battery, no ribbons, no glass...) are already done.
## Parts are never dropped off the bench: a bad placement leaves them in the tray.
##
## Tools matter: each screw needs the driver that fits its head, the lid needs
## the pry tool, the tester finds dead parts, the iron warms loose joints and the
## suction cup lifts cracked glass. Nothing ever fails for good; a wrong move is
## just refused and counted as a slip, and an out-of-order move gets a gentle note.

const MatParts = preload("res://scripts/mat_parts.gd")
const TOOLS := ["hand", "phillips", "torx", "pry", "probe", "iron", "suction", "sponge", "spray"]
const SOCKETS := ["slot_a", "slot_b"]

var device: Dictionary
var steps: Array
var tool := "hand"
var screws_out := {}
var screws_in := {}
var shell_open := false
var shell_closed := false
var grime_done := {}
var tested := {}
var broken_out := {}
var installed := {}
## Keyed parts sit loose in their socket until they face the right way and are pressed in.
## The value is 1 while the notch is on the wrong side, 0 once it lines up.
var loose := {}
var joints := {}
## Trace lines on the board, keyed by their index. Lifting a finger never clears these.
var lines_done := {}
var face_out := false
var face_in := false
var battery_out := false
var battery_in := false
var ribbons_open := {}
var ribbons_shut := {}
var shield_off := false
var shield_back := false
## Extra covers pried off one at a time while the shell is opening, then dragged back.
var panels_off := {}
var panels_back := {}
var sticker_on := false
var powered := false
var held := ""
var hints_used := 0
var slips := 0


func _init(p_device: Dictionary, p_steps: Array) -> void:
	device = p_device.duplicate(true)
	steps = p_steps.duplicate()
	for id in device.get("screws", []):
		screws_out[str(id)] = false
		screws_in[str(id)] = false
	var pieces: Array = device.get("clean_parts", [])
	if not pieces.is_empty():
		for part in pieces:
			grime_done[str(part.get("id", ""))] = false
	else:
		for id in device.get("grime", []):
			grime_done[str(id)] = false
	var trace = device.get("traces", {})
	if trace is Dictionary:
		var index := 0
		for _line in trace.get("lines", []):
			lines_done[str(index)] = false
			index += 1
	for part in device.get("parts", []):
		var part_id := str(part.get("id", ""))
		broken_out[part_id] = false
		installed[part_id] = false
	for slot in sockets():
		tested[slot] = false
	for id in device.get("solder", []):
		joints[str(id)] = false
	for id in device.get("ribbons", []):
		ribbons_open[str(id)] = false
		ribbons_shut[str(id)] = false
	for panel_id in MatParts.panel_ids(device):
		panels_off[str(panel_id)] = false
		panels_back[str(panel_id)] = false


func current_step() -> String:
	for step in steps:
		if not _done(str(step)):
			return str(step)
	return "done"


func is_complete() -> bool:
	return powered and current_step() == "done"


## Steps this gadget really uses, for the step tracker.
func active_steps() -> Array:
	var out: Array = []
	for step in steps:
		if uses_step(str(step)):
			out.append(str(step))
	return out


func uses_step(step: String) -> bool:
	match step:
		"face_off", "face_on":
			return has_face()
		"battery_out", "battery_in":
			return has_battery()
		"unclip_ribbons", "clip_ribbons":
			return not ribbons_open.is_empty()
		"lift_shield", "shield_on":
			return has_shield()
		"solder":
			return not joints.is_empty()
		"place_sticker":
			return has_sticker()
	return true


# ---------------------------------------------------------------- tools and scoring

func pick_tool(name: String) -> bool:
	if not TOOLS.has(name):
		return false
	tool = name
	return true


func screw_head(id: String) -> String:
	var heads: Dictionary = device.get("screw_heads", {})
	return str(heads.get(id, device.get("screw_head", "phillips")))


## The tool the current step wants, so hints can point at the rack.
func tool_for_step() -> String:
	match current_step():
		"unscrew":
			for id in device.get("screws", []):
				if not screws_out[str(id)]:
					return screw_head(str(id))
		"rescrew":
			for id in device.get("screws", []):
				if not screws_in[str(id)]:
					return screw_head(str(id))
		"open_shell":
			return "pry"
		"diagnose":
			return "probe"
		"solder":
			return "iron"
		"clean":
			return clean_tool(next_clean_id())
		"face_off":
			return "suction"
	return "hand"


## Every tool any step of this gadget needs; the shop uses it to tell which
## gadgets wait on a tool the player has not bought yet.
static func tools_needed(p_device: Dictionary) -> Array:
	var out := ["pry", "probe"]
	var heads := {str(p_device.get("screw_head", "phillips")): true}
	var extra: Dictionary = p_device.get("screw_heads", {})
	for key in extra.keys():
		heads[str(extra[key])] = true
	for head in heads.keys():
		out.append(head)
	# The first gadget's board keeps an iron on the stand, so day one
	# doesn't wait on the shop. Later gadgets still ask you to buy one.
	var tutorial := int(p_device.get("day", 9)) == 1 and int(p_device.get("order", 9)) == 1
	if not p_device.get("solder", []).is_empty() and not tutorial:
		out.append("iron")
	if p_device.get("face", null) is Dictionary:
		out.append("suction")
	return out


func note_slip() -> void:
	slips += 1


func note_hint() -> void:
	hints_used += 1


## Three stars for a clean repair; one comes off for using Hint,
## one for three or more slips. Never fewer than one.
func stars() -> int:
	var score := 3
	if hints_used > 0:
		score -= 1
	if slips >= 3:
		score -= 1
	return maxi(score, 1)


# ---------------------------------------------------------------- parts and sockets

func has_sticker() -> bool:
	var sticker = device.get("sticker", null)
	return sticker is Dictionary and not str(sticker.get("id", "")).is_empty()


func has_face() -> bool:
	var face = device.get("face", null)
	return face is Dictionary and not str(face.get("id", "")).is_empty()


func has_battery() -> bool:
	var battery = device.get("battery", null)
	return battery is Dictionary and not str(battery.get("id", "")).is_empty()


func has_shield() -> bool:
	return bool(device.get("shield", false))


func part_slot(part_id: String) -> String:
	for part in device.get("parts", []):
		if str(part.get("id", "")) == part_id:
			return str(part.get("slot", ""))
	return ""


func is_keyed(part_id: String) -> bool:
	for part in device.get("parts", []):
		if str(part.get("id", "")) == part_id:
			return bool(part.get("keyed", false))
	return false


func sticker_slot() -> String:
	if not has_sticker():
		return ""
	return str(device["sticker"].get("slot", ""))


## Sockets that hold something: every broken part, plus the healthy decoy.
func sockets() -> Array:
	var out: Array = []
	for slot in SOCKETS:
		if not part_in(slot).is_empty():
			out.append(slot)
	return out


## The part sitting in a socket: {id, name, slot, faulty}.
func part_in(slot: String) -> Dictionary:
	for part in device.get("parts", []):
		if str(part.get("slot", "")) == slot:
			return {"id": str(part.get("id", "")), "name": str(part.get("name", "")), "slot": slot, "faulty": true}
	var healthy = device.get("healthy", null)
	if healthy is Dictionary and str(healthy.get("slot", "")) == slot:
		return {"id": str(healthy.get("id", "")), "name": str(healthy.get("name", "")), "slot": slot, "faulty": false}
	return {}


func is_faulty(slot: String) -> bool:
	return bool(part_in(slot).get("faulty", false))


# ---------------------------------------------------------------- actions

func unscrew(id: String) -> bool:
	if current_step() != "unscrew":
		return false
	if not screws_out.has(id) or screws_out[id]:
		return false
	if tool != screw_head(id):
		return false
	screws_out[id] = true
	return true


func remove_face() -> bool:
	if current_step() != "face_off" or tool != "suction":
		return false
	face_out = true
	return true


func open_shell() -> bool:
	if current_step() != "open_shell" or tool != "pry":
		return false
	for id in panels_off.keys():
		panels_off[id] = true
	shell_open = true
	return true


## Pry the next cover off. The last one opens the shell.
func lift_panel(id: String) -> bool:
	if current_step() != "open_shell" or tool != "pry":
		return false
	if not panels_off.has(id) or bool(panels_off[id]):
		return false
	if not MatParts.can_lift(self, MatParts.by_id(device, id)):
		return false
	panels_off[id] = true
	if _all_flags(panels_off):
		shell_open = true
	return true


func return_panel(id: String) -> bool:
	if current_step() != "close_shell":
		return false
	if not bool(panels_off.get(id, false)) or bool(panels_back.get(id, false)):
		return false
	if not MatParts.can_return(self, MatParts.by_id(device, id)):
		return false
	panels_back[id] = true
	if _all_flags(panels_back):
		shell_closed = true
	return true


func remove_battery() -> bool:
	if current_step() != "battery_out":
		return false
	battery_out = true
	return true


func unclip(id: String) -> bool:
	if current_step() != "unclip_ribbons" or not ribbons_open.has(id) or ribbons_open[id]:
		return false
	ribbons_open[id] = true
	return true


func lift_shield() -> bool:
	if current_step() != "lift_shield":
		return false
	shield_off = true
	return true


func clean_parts() -> Array:
	var raw = device.get("clean_parts", [])
	return raw if raw is Array else []


func clean_part(id: String) -> Dictionary:
	for part in clean_parts():
		if str(part.get("id", "")) == id:
			return part
	return {}


## The cleaner this piece wants, or "" when it is just a dust speck.
func clean_tool(id: String) -> String:
	var part := clean_part(id)
	if part.is_empty():
		return ""
	return str(part.get("tool", "sponge"))


func next_clean_id() -> String:
	for part in clean_parts():
		var id := str(part.get("id", ""))
		if grime_done.has(id) and not grime_done[id]:
			return id
	for id in grime_done.keys():
		if not grime_done[id]:
			return str(id)
	return ""


func clean(id: String) -> bool:
	if current_step() != "clean":
		return false
	if not grime_done.has(id) or grime_done[id]:
		return false
	var need := clean_tool(id)
	if need != "" and tool != need:
		return false
	grime_done[id] = true
	return true


func has_traces() -> bool:
	return not lines_done.is_empty()


func trace_lines() -> Array:
	var spec = device.get("traces", {})
	if spec is Dictionary:
		return spec.get("lines", [])
	return []


func trace_joints() -> Dictionary:
	var spec = device.get("traces", {})
	if spec is Dictionary and spec.get("joints", {}) is Dictionary:
		return spec["joints"]
	return {}


func trace_joint(id: String) -> Vector2:
	var raw = trace_joints().get(id, null)
	if raw is Array and raw.size() >= 2:
		return Vector2(float(raw[0]), float(raw[1]))
	return Vector2.ZERO


## Marks one line done. The iron has to be in hand; Skip does not use this.
func finish_line(index: int) -> bool:
	if current_step() != "solder" or tool != "iron":
		return false
	var key := str(index)
	if not lines_done.has(key) or lines_done[key]:
		return false
	lines_done[key] = true
	if _all_true(lines_done):
		_seal_joints()
	return true


## Finishes the board no matter which tool is in hand. Nothing can block it.
func skip_traces() -> bool:
	if current_step() != "solder" or lines_done.is_empty():
		return false
	for key in lines_done.keys():
		lines_done[key] = true
	_seal_joints()
	return true


func _seal_joints() -> void:
	for key in joints.keys():
		joints[key] = true


## Touch a socket with the tester probe. Returns the reading: "dead", "ok", or "" if refused.
func probe(slot: String) -> String:
	if current_step() != "diagnose" or tool != "probe" or not tested.has(slot):
		return ""
	tested[slot] = true
	return "dead" if is_faulty(slot) else "ok"


func remove_broken(id: String) -> bool:
	if current_step() != "swap_parts":
		return false
	if not broken_out.has(id) or broken_out[id]:
		return false
	broken_out[id] = true
	return true


func hold_good(id: String) -> bool:
	if current_step() != "swap_parts":
		return false
	if not broken_out.get(id, false) or installed.get(id, false) or loose.has(id):
		return false
	held = "good:" + id
	return true


## Drops a new part into its socket. A keyed part lands loose and the wrong way
## round, so it still needs turning and pressing in; others snap in at once.
func place_good(id: String, slot_id: String) -> bool:
	if current_step() != "swap_parts":
		return false
	if not broken_out.get(id, false) or installed.get(id, false) or loose.has(id):
		return false
	var own := part_slot(id)
	if own.is_empty() or slot_id != own:
		return false
	if held == "good:" + id:
		held = ""
	if is_keyed(id):
		loose[id] = 1
	else:
		installed[id] = true
	return true


func rotate_part(id: String) -> bool:
	if current_step() != "swap_parts" or not loose.has(id):
		return false
	loose[id] = 1 - int(loose[id])
	return true


## Presses a loose keyed part home. Refused while the notch is on the wrong side.
func seat_part(id: String) -> bool:
	if current_step() != "swap_parts" or not loose.has(id) or int(loose[id]) != 0:
		return false
	loose.erase(id)
	installed[id] = true
	return true


func solder(id: String) -> bool:
	if current_step() != "solder" or tool != "iron":
		return false
	if not joints.has(id) or joints[id]:
		return false
	joints[id] = true
	return true


func hold_sticker() -> bool:
	if current_step() != "place_sticker" or sticker_on or not has_sticker():
		return false
	held = "sticker"
	return true


func place_sticker(slot_id: String) -> bool:
	if current_step() != "place_sticker" or not has_sticker() or sticker_on:
		return false
	# A sticker accepts only the slot named on the device. Anywhere else is a miss.
	if slot_id != sticker_slot():
		return false
	sticker_on = true
	if held == "sticker":
		held = ""
	return true


func release_hold() -> void:
	held = ""


func place_shield() -> bool:
	if current_step() != "shield_on":
		return false
	shield_back = true
	return true


func clip(id: String) -> bool:
	if current_step() != "clip_ribbons" or not ribbons_shut.has(id) or ribbons_shut[id]:
		return false
	ribbons_shut[id] = true
	return true


func insert_battery() -> bool:
	if current_step() != "battery_in":
		return false
	battery_in = true
	return true


func close_shell() -> bool:
	if current_step() != "close_shell" or held != "":
		return false
	for id in panels_back.keys():
		panels_back[id] = true
	shell_closed = true
	return true


func rescrew(id: String) -> bool:
	if current_step() != "rescrew":
		return false
	if not screws_in.has(id) or screws_in[id] or not screws_out.get(id, false):
		return false
	if tool != screw_head(id):
		return false
	screws_in[id] = true
	return true


func place_face() -> bool:
	if current_step() != "face_on":
		return false
	face_in = true
	return true


func power_on() -> bool:
	if current_step() != "power_on":
		return false
	powered = true
	return true


## Is the inside covered by the shield right now?
func shield_covering() -> bool:
	return has_shield() and (not shield_off or shield_back)


## Puts held, loose or seated replacements back in the tray. Once the shield or
## lid is back on, the new parts are sealed in and stay put.
func reset_parts() -> String:
	held = ""
	if shell_closed or shield_back:
		return "sealed"
	var changed := false
	for id in installed.keys():
		if installed[id]:
			installed[id] = false
			changed = true
	if not loose.is_empty():
		loose.clear()
		changed = true
	if sticker_on:
		sticker_on = false
		changed = true
	return "returned" if changed else "clear"


func hint() -> Dictionary:
	var step := current_step()
	var need := tool_for_step()
	match step:
		"unscrew":
			for id in device.get("screws", []):
				var screw_id := str(id)
				if not screws_out[screw_id]:
					return {"target": "screw_%s" % screw_id, "tool": need, "text": "Twist out the highlighted screw with the %s driver." % _tool_name(need)}
		"face_off":
			return {"target": "face", "tool": need, "text": "Hold the suction cup on the cracked %s, then pull it away." % _face_name()}
		"open_shell":
			var nxt: Dictionary = MatParts.next_panel(self)
			if not nxt.is_empty() and MatParts.free_order(device):
				return {"target": "lift_%s" % str(nxt.get("id", "")), "tool": need, "text": "Pry the %s off." % str(nxt.get("name", "cover"))}
			if not nxt.is_empty():
				return {"target": "shell", "tool": need, "text": "Pry the %s off." % str(nxt.get("name", "cover"))}
			return {"target": "shell", "tool": need, "text": "Pry the lid up with the pry tool."}
		"battery_out":
			return {"target": "battery", "tool": need, "text": "Slide the battery out to the tray."}
		"unclip_ribbons":
			for id in device.get("ribbons", []):
				if not ribbons_open[str(id)]:
					return {"target": "ribbon_%s" % str(id), "tool": need, "text": "Flick this ribbon latch up."}
		"lift_shield":
			return {"target": "shield", "tool": need, "text": "Lift the metal shield off and set it aside."}
		"clean":
			var piece_id := next_clean_id()
			if piece_id != "":
				var piece := clean_part(piece_id)
				var piece_name := str(piece.get("name", "piece"))
				var verb := "Spray and wipe" if need == "spray" else "Scrub"
				return {"target": "grime_%s" % piece_id, "tool": need if need != "" else "hand", "text": "%s the %s." % [verb, piece_name]}
		"diagnose":
			for slot in sockets():
				if not tested[slot]:
					return {"target": "probe_%s" % slot, "tool": need, "text": "Touch the tester probe to this part."}
		"swap_parts":
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				var part_name := str(part.get("name", "part"))
				if not broken_out[part_id]:
					return {"target": "broken_%s" % part_id, "tool": need, "text": "Pull out the dead %s." % part_name}
				if loose.has(part_id):
					if int(loose[part_id]) != 0:
						return {"target": "turn_%s" % part_id, "tool": need, "text": "Tap the %s to turn it so the notches line up." % part_name}
					return {"target": "seat_%s" % part_id, "tool": need, "text": "Press and hold the %s to seat it." % part_name}
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				if not installed[part_id]:
					return {"target": "good_%s" % part_id, "tool": need, "text": "Snap in a new %s." % str(part.get("name", "part"))}
		"solder":
			if has_traces():
				for index in lines_done.size():
					if not lines_done[str(index)]:
						return {"target": "line_%d" % index, "tool": need, "text": "Drag the iron along this line. Skip is there if you want it."}
			for id in device.get("solder", []):
				if not joints[str(id)]:
					return {"target": "joint_%s" % str(id), "tool": need, "text": "Hold the iron on this joint until it glows."}
		"place_sticker":
			var sticker_name := str(device["sticker"].get("name", "badge"))
			return {"target": "sticker", "tool": need, "text": "Set the %s in its own slot." % sticker_name}
		"shield_on":
			return {"target": "shield", "tool": need, "text": "Set the shield back over the board."}
		"clip_ribbons":
			for id in device.get("ribbons", []):
				if not ribbons_shut[str(id)]:
					return {"target": "ribbon_%s" % str(id), "tool": need, "text": "Press this ribbon latch down."}
		"battery_in":
			return {"target": "battery", "tool": need, "text": "Slide the battery back into its bay."}
		"close_shell":
			var back: Dictionary = MatParts.next_return(self)
			if not back.is_empty():
				return {"target": "panel_%s" % str(back.get("id", "")), "tool": need, "text": "Drag the %s back onto the gadget." % str(back.get("name", "piece"))}
			return {"target": "shell", "tool": need, "text": "Close the shell."}
		"rescrew":
			for id in device.get("screws", []):
				var screw_id := str(id)
				if not screws_in[screw_id]:
					return {"target": "screw_%s" % screw_id, "tool": need, "text": "Put this screw back with the %s driver." % _tool_name(need)}
		"face_on":
			return {"target": "face", "tool": need, "text": "Fit the new %s." % _face_name()}
		"power_on":
			return {"target": "power", "tool": need, "text": "Press power."}
		_:
			return {"target": "", "tool": "hand", "text": "It works."}
	return {"target": "", "tool": "hand", "text": ""}


func _face_name() -> String:
	if not has_face():
		return "glass"
	return str(device["face"].get("name", "glass")).to_lower()


static func _tool_name(name: String) -> String:
	match name:
		"phillips":
			return "Phillips (+)"
		"torx":
			return "Torx (star)"
		"pry":
			return "pry"
		"probe":
			return "tester"
		"iron":
			return "soldering iron"
		"suction":
			return "suction cup"
		"sponge":
			return "sponge"
		"spray":
			return "spray bottle"
	return "bare hand"


func _done(step: String) -> bool:
	match step:
		"unscrew":
			return _all_true(screws_out)
		"face_off":
			return not has_face() or face_out
		"open_shell":
			return shell_open
		"battery_out":
			return not has_battery() or battery_out
		"unclip_ribbons":
			return _none_or_all(ribbons_open)
		"lift_shield":
			return not has_shield() or shield_off
		"clean":
			return _all_true(grime_done)
		"diagnose":
			return _all_true(tested)
		"swap_parts":
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				if not broken_out.get(part_id, false) or not installed.get(part_id, false):
					return false
			return not device.get("parts", []).is_empty()
		"solder":
			if has_traces():
				return _all_true(lines_done)
			return _none_or_all(joints)
		"place_sticker":
			return (not has_sticker()) or sticker_on
		"shield_on":
			return not has_shield() or shield_back
		"clip_ribbons":
			return _none_or_all(ribbons_shut)
		"battery_in":
			return not has_battery() or battery_in
		"close_shell":
			return shell_closed
		"rescrew":
			return _all_true(screws_in)
		"face_on":
			return not has_face() or face_in
		"power_on":
			return powered
		_:
			return false


func _all_true(flags: Dictionary) -> bool:
	if flags.is_empty():
		return false
	return _all_flags(flags)


func _all_flags(flags: Dictionary) -> bool:
	for key in flags.keys():
		if not flags[key]:
			return false
	return true


func _none_or_all(flags: Dictionary) -> bool:
	return flags.is_empty() or _all_true(flags)
