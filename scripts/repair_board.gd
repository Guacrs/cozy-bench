extends RefCounted

## Turns a device plus the shared layout into the hit targets for one step.
## The repair screen and the headless tests both go through this.

const Reach = preload("res://scripts/reach.gd")
const PART_SLOTS := ["slot_a", "slot_b"]
const STICKER_SLOT := "slot_sticker"
const KINDS := ["handheld", "headset", "capture", "mic", "stick", "gamepad"]
const HEADS := ["phillips", "torx"]
const RACK := ["phillips", "torx", "pry", "probe"]


static func targets_for(device: Dictionary, layout: Dictionary, session) -> Array:
	var step := str(session.current_step())
	var out: Array = []
	if step == "unscrew":
		for id in device.get("screws", []):
			var screw_id := str(id)
			if not session.screws_out.get(screw_id, false):
				out.append(_target("screw_%s" % screw_id, layout["screws"][screw_id]))
	elif step == "open_shell" or step == "close_shell":
		out.append(_target("shell", layout["shell"]))
	elif step == "clean":
		for id in device.get("grime", []):
			var grime_id := str(id)
			if not session.grime_done.get(grime_id, false):
				out.append(_target("grime_%s" % grime_id, layout["grime"][grime_id]))
	elif step == "diagnose":
		for slot in session.sockets():
			if not session.tested.get(slot, false):
				out.append(_target("probe_%s" % slot, layout["slots"][slot]))
	elif step == "swap_parts":
		var index := 0
		for part in device.get("parts", []):
			var part_id := str(part.get("id", ""))
			if not session.broken_out.get(part_id, false):
				out.append(_target("broken_%s" % part_id, layout["slots"][str(part.get("slot", ""))]))
			elif not session.installed.get(part_id, false):
				var tray_key := "part0" if index == 0 else "part1"
				out.append(_target("good_%s" % part_id, layout["tray"][tray_key]))
			index += 1
	elif step == "place_sticker" and session.has_sticker() and not session.sticker_on:
		out.append(_target("sticker", layout["tray"]["sticker"]))
	elif step == "rescrew":
		for id in device.get("screws", []):
			var screw_id := str(id)
			if not session.screws_in.get(screw_id, false):
				out.append(_target("screw_%s" % screw_id, layout["screw_dish"][screw_id]))
	elif step == "power_on":
		out.append(_target("power", layout["power"]))
	return out


static func apply(session, target_id: String) -> bool:
	if target_id.begins_with("screw_"):
		var screw_id := target_id.trim_prefix("screw_")
		if session.current_step() == "unscrew":
			return session.unscrew(screw_id)
		return session.rescrew(screw_id)
	if target_id == "shell":
		if session.current_step() == "open_shell":
			return session.open_shell()
		return session.close_shell()
	if target_id.begins_with("grime_"):
		return session.clean(target_id.trim_prefix("grime_"))
	if target_id.begins_with("probe_"):
		return not str(session.probe(target_id.trim_prefix("probe_"))).is_empty()
	if target_id.begins_with("broken_"):
		return session.remove_broken(target_id.trim_prefix("broken_"))
	if target_id.begins_with("good_"):
		var part_id := target_id.trim_prefix("good_")
		return session.place_good(part_id, session.part_slot(part_id))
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
		var tray_key := "part0" if index == 0 else "part1"
		if not layout["tray"].has(tray_key):
			errors.append("%s is missing tray cell %s" % [id, tray_key])
		else:
			var tray_rect := Reach.rect(layout["tray"][tray_key])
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
	for group in ["screws", "screw_dish", "grime", "slots", "tray"]:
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
