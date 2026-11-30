extends RefCounted

## Data-driven repair. Every device walks the same step list.
## Parts are never dropped off the bench: a bad placement leaves them in the tray.

var device: Dictionary
var steps: Array
var screws_out := {}
var screws_in := {}
var shell_open := false
var shell_closed := false
var grime_done := {}
var broken_out := {}
var installed := {}
var sticker_on := false
var powered := false
var held := ""


func _init(p_device: Dictionary, p_steps: Array) -> void:
	device = p_device.duplicate(true)
	steps = p_steps.duplicate()
	for id in device.get("screws", []):
		screws_out[str(id)] = false
		screws_in[str(id)] = false
	for id in device.get("grime", []):
		grime_done[str(id)] = false
	for part in device.get("parts", []):
		var part_id := str(part.get("id", ""))
		broken_out[part_id] = false
		installed[part_id] = false


func current_step() -> String:
	for step in steps:
		if not _done(str(step)):
			return str(step)
	return "done"


func is_complete() -> bool:
	return powered and current_step() == "done"


func has_sticker() -> bool:
	var sticker = device.get("sticker", null)
	return sticker is Dictionary and not str(sticker.get("id", "")).is_empty()


func part_slot(part_id: String) -> String:
	for part in device.get("parts", []):
		if str(part.get("id", "")) == part_id:
			return str(part.get("slot", ""))
	return ""


func sticker_slot() -> String:
	if not has_sticker():
		return ""
	return str(device["sticker"].get("slot", ""))


func unscrew(id: String) -> bool:
	if current_step() != "unscrew":
		return false
	if not screws_out.has(id) or screws_out[id]:
		return false
	screws_out[id] = true
	return true


func open_shell() -> bool:
	if current_step() != "open_shell":
		return false
	shell_open = true
	return true


func clean(id: String) -> bool:
	if current_step() != "clean":
		return false
	if not grime_done.has(id) or grime_done[id]:
		return false
	grime_done[id] = true
	return true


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
	if not broken_out.get(id, false) or installed.get(id, false):
		return false
	held = "good:" + id
	return true


func place_good(id: String, slot_id: String) -> bool:
	if current_step() != "swap_parts":
		return false
	if not broken_out.get(id, false) or installed.get(id, false):
		return false
	var own := part_slot(id)
	if own.is_empty() or slot_id != own:
		return false
	installed[id] = true
	if held == "good:" + id:
		held = ""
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


func close_shell() -> bool:
	if current_step() != "close_shell" or held != "":
		return false
	shell_closed = true
	return true


func rescrew(id: String) -> bool:
	if current_step() != "rescrew":
		return false
	if not screws_in.has(id) or screws_in[id] or not screws_out.get(id, false):
		return false
	screws_in[id] = true
	return true


func power_on() -> bool:
	if current_step() != "power_on":
		return false
	powered = true
	return true


## Puts a held or seated replacement back in the tray. Sealed gadgets stay sealed.
func reset_parts() -> String:
	held = ""
	if shell_closed:
		return "sealed"
	var changed := false
	for id in installed.keys():
		if installed[id]:
			installed[id] = false
			changed = true
	if sticker_on:
		sticker_on = false
		changed = true
	return "returned" if changed else "clear"


func hint() -> Dictionary:
	var step := current_step()
	match step:
		"unscrew":
			for id in device.get("screws", []):
				var screw_id := str(id)
				if not screws_out[screw_id]:
					return {"target": "screw_%s" % screw_id, "text": "Unscrew the highlighted screw."}
		"open_shell":
			return {"target": "shell", "text": "Lift the shell."}
		"clean":
			for id in device.get("grime", []):
				var grime_id := str(id)
				if not grime_done[grime_id]:
					return {"target": "grime_%s" % grime_id, "text": "Wipe the highlighted grime."}
		"swap_parts":
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				if not broken_out[part_id]:
					return {
						"target": "broken_%s" % part_id,
						"text": "Lift out the broken %s." % str(part.get("name", "part")),
					}
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				if not installed[part_id]:
					return {
						"target": "good_%s" % part_id,
						"text": "Snap in a new %s." % str(part.get("name", "part")),
					}
		"place_sticker":
			var sticker_name := str(device["sticker"].get("name", "badge"))
			return {"target": "sticker", "text": "Set the %s in its own slot." % sticker_name}
		"close_shell":
			return {"target": "shell", "text": "Close the shell."}
		"rescrew":
			for id in device.get("screws", []):
				var screw_id := str(id)
				if not screws_in[screw_id]:
					return {"target": "screw_%s" % screw_id, "text": "Put this screw back."}
		"power_on":
			return {"target": "power", "text": "Press power."}
		_:
			return {"target": "", "text": "It works."}
	return {"target": "", "text": ""}


func _done(step: String) -> bool:
	match step:
		"unscrew":
			return _all_true(screws_out)
		"open_shell":
			return shell_open
		"clean":
			return _all_true(grime_done)
		"swap_parts":
			for part in device.get("parts", []):
				var part_id := str(part.get("id", ""))
				if not broken_out.get(part_id, false) or not installed.get(part_id, false):
					return false
			return not device.get("parts", []).is_empty()
		"place_sticker":
			return (not has_sticker()) or sticker_on
		"close_shell":
			return shell_closed
		"rescrew":
			return _all_true(screws_in)
		"power_on":
			return powered
		_:
			return false


func _all_true(flags: Dictionary) -> bool:
	if flags.is_empty():
		return false
	for key in flags.keys():
		if not flags[key]:
			return false
	return true
