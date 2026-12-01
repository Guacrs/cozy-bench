extends RefCounted

const DataBank = preload("res://scripts/data_bank.gd")
const Reach = preload("res://scripts/reach.gd")
const RepairSession = preload("res://scripts/repair_session.gd")
const RepairBoard = preload("res://scripts/repair_board.gd")
const ProgressStore = preload("res://scripts/progress_store.gd")
const BillingService = preload("res://scripts/placeholder_billing.gd")

const EXPECTED_STEPS := [
	"unscrew", "face_off", "open_shell", "battery_out", "unclip_ribbons", "lift_shield",
	"clean", "diagnose", "swap_parts", "solder", "place_sticker",
	"shield_on", "clip_ribbons", "battery_in", "close_shell", "rescrew", "face_on", "power_on",
]
const LAYER_STEPS := ["face_off", "battery_out", "unclip_ribbons", "lift_shield", "solder"]
const BANNED := [
	"nintendo", "playstation", "xbox", "sony", "microsoft", "atari",
	"steam deck", "joy-con", "joycon", "dualshock", "elgato",
]

var failures := 0


func run() -> int:
	failures = 0
	_expect(_compiles("res://scripts/shell.gd"), "shell script compiles")
	_expect(_compiles("res://scripts/repair_view.gd"), "repair view compiles")
	_expect(_compiles("res://scripts/device_art.gd"), "device art compiles")
	_expect(load("res://scenes/main.tscn") is PackedScene, "main scene loads")
	var steps: Array = DataBank.load_action_steps()
	var layout: Dictionary = DataBank.load_layout()
	var devices: Array = DataBank.load_devices()
	_expect(steps == EXPECTED_STEPS, "shared action set runs unscrew through power-on with every layer in order")
	_expect(devices.size() == 6, "catalog has 6 devices, found %d" % devices.size())
	var names := {}
	var ids := {}
	for device in devices:
		var device_name := str(device.get("name", ""))
		_expect(not names.has(device_name), "device name %s is unique" % device_name)
		names[device_name] = true
		var device_id := str(device.get("id", ""))
		_expect(not ids.has(device_id), "device id %s is unique, so it has its own saved progress" % device_id)
		ids[device_id] = true
		_repair_device(device, layout, steps, false)
	_repair_device(_synthetic(false), layout, steps, true)
	_repair_device(_synthetic(true), layout, steps, true)
	for device in devices:
		_soft_locks(device, layout, steps)
		_fuzz(device, layout, steps)
	_layers(devices, layout, steps)
	_tools_and_faults(devices, steps)
	_variety(devices)
	_geometry(layout)
	_billing()
	_progress()
	_no_brands_or_ads()
	_stories(devices)
	if failures == 0:
		print("REPAIR CHECKS PASSED")
	else:
		print("FAILED %d CHECKS" % failures)
	return failures


func _repair_device(device: Dictionary, layout: Dictionary, steps: Array, synthetic: bool) -> void:
	var label := str(device.get("id", "device"))
	var errors := RepairBoard.validate(device, layout)
	if not errors.is_empty():
		for err in errors:
			_expect(false, "%s layout: %s" % [label, err])
		return
	if not synthetic:
		_expect(true, "%s parts and hit areas are reachable" % label)
	var session = RepairSession.new(device, steps)
	_expect(not session.power_on(), "%s ignores an early power-on" % label)
	_expect(not session.is_complete(), "%s is not complete after a refused power-on" % label)
	var guard := 0
	while not session.is_complete() and guard < 160:
		guard += 1
		if not _targets_ok(device, layout, session, "%s step %d" % [label, guard]):
			return
		var hint: Dictionary = session.hint()
		if not RepairBoard.apply_hint(session):
			_expect(false, "%s hint %s did not advance the repair" % [label, str(hint.get("target", ""))])
			return
	_expect(session.is_complete() and session.powered, "%s full repair reaches power-on" % label)
	_expect(guard < 160, "%s repair finished without looping" % label)


func _soft_locks(device: Dictionary, layout: Dictionary, steps: Array) -> void:
	var label := str(device.get("id", "device"))
	var session = RepairSession.new(device, steps)
	_expect(_until(session, "swap_parts"), "%s can reach the parts step" % label)
	var first: Dictionary = device["parts"][0]
	var part_id := str(first.get("id", ""))
	var own_slot := str(first.get("slot", ""))
	_expect(not session.place_good(part_id, own_slot), "%s cannot install %s before it is removed" % [label, part_id])
	_expect(session.remove_broken(part_id), "%s removes broken %s" % [label, part_id])
	var wrong := "slot_b" if own_slot == "slot_a" else "slot_a"
	_expect(not session.place_good(part_id, wrong), "%s rejects %s in %s" % [label, part_id, wrong])
	_expect(not session.place_good(part_id, "slot_sticker"), "%s rejects %s in the sticker slot" % [label, part_id])
	_expect(not session.installed[part_id], "%s keeps %s in the tray after a miss" % [label, part_id])
	_expect(session.hold_good(part_id), "%s can pick up %s" % [label, part_id])
	_expect(session.reset_parts() != "sealed", "%s reset works while the shell is open" % label)
	_expect(session.held == "", "%s reset clears a held part" % label)
	_expect(session.place_good(part_id, own_slot), "%s drops %s into %s after a reset" % [label, part_id, own_slot])
	if session.has_sticker():
		_expect(_until(session, "place_sticker"), "%s can reach the sticker step" % label)
		_expect(not session.place_sticker("slot_a"), "%s sticker refuses the part slot" % label)
		_expect(not session.place_sticker("off_the_bench"), "%s sticker refuses an unknown slot" % label)
		_expect(not session.sticker_on, "%s sticker is still in the tray" % label)
		_expect(session.place_sticker(session.sticker_slot()), "%s sticker snaps only into its own slot" % label)
		session.reset_parts()
		_expect(not session.sticker_on, "%s reset returns the sticker" % label)
	var guard := 0
	while not session.is_complete() and guard < 160:
		guard += 1
		if not RepairBoard.apply_hint(session):
			_expect(false, "%s could not finish after a reset" % label)
			return
	_expect(session.is_complete(), "%s still powers on after misses and a reset" % label)


## Throws thousands of random touches at a gadget, including wrong tools,
## out-of-order targets and resets, then checks the hints can still finish it.
func _fuzz(device: Dictionary, layout: Dictionary, steps: Array) -> void:
	var label := str(device.get("id", "device"))
	var rng := RandomNumberGenerator.new()
	rng.seed = label.hash()
	var ids: Array = ["shell", "face", "battery", "shield", "sticker", "power", "nonsense"]
	for id in device.get("screws", []):
		ids.append("screw_%s" % id)
	for id in device.get("grime", []):
		ids.append("grime_%s" % id)
	for slot in ["slot_a", "slot_b", "slot_sticker"]:
		ids.append("probe_%s" % slot)
	for part in device.get("parts", []):
		for verb in ["broken", "good", "turn", "seat"]:
			ids.append("%s_%s" % [verb, part["id"]])
	for id in ["r0", "r1"]:
		ids.append("ribbon_%s" % id)
	for id in ["j0", "j1"]:
		ids.append("joint_%s" % id)
	var worst := 0
	for round_index in 30:
		var session = RepairSession.new(device, steps)
		for i in 220:
			var roll := rng.randi_range(0, 9)
			if roll == 0:
				session.reset_parts()
			elif roll <= 2:
				session.pick_tool(str(RepairSession.TOOLS[rng.randi_range(0, RepairSession.TOOLS.size() - 1)]))
			elif roll == 3:
				RepairBoard.apply_hint(session)
			else:
				RepairBoard.apply(session, str(ids[rng.randi_range(0, ids.size() - 1)]))
		var guard := 0
		while not session.is_complete() and guard < 160:
			guard += 1
			if RepairBoard.targets_for(device, layout, session).is_empty() or not RepairBoard.apply_hint(session):
				break
		worst = maxi(worst, guard)
		if not session.is_complete():
			_expect(false, "%s soft-locked after random touches (round %d, step %s)" % [label, round_index, session.current_step()])
			return
	_expect(true, "%s survives 30 rounds of random touches and still powers on" % label)


func _layers(devices: Array, layout: Dictionary, steps: Array) -> void:
	var seen := {}
	for device in devices:
		var s = RepairSession.new(device, steps)
		for step in LAYER_STEPS:
			if s.uses_step(step):
				seen[step] = true
	for step in LAYER_STEPS:
		_expect(seen.has(step), "some gadget uses the %s layer" % step)
	_expect(RepairSession.new(devices[0], steps).active_steps().size() <= 9, "the first gadget stays a short tutorial")

	# Reassembly order: each piece goes back only in its turn, and early touches change nothing.
	var full: Dictionary = _synthetic(true)
	full["battery"] = {"id": "cell", "name": "Cell"}
	full["ribbons"] = ["r0", "r1"]
	full["shield"] = true
	full["solder"] = ["j0"]
	full["face"] = {"id": "glass", "name": "Glass", "style": "screen"}
	full["parts"][0]["keyed"] = true
	_expect(RepairBoard.validate(full, layout).is_empty(), "a gadget with every layer passes the validator")
	var s = RepairSession.new(full, steps)
	_expect(s.active_steps() == EXPECTED_STEPS, "a gadget with every layer walks every step")
	s.pick_tool("phillips")
	s.unscrew("s0")
	s.pick_tool("hand")
	_expect(not s.remove_face(), "cracked glass needs the suction cup")
	s.pick_tool("suction")
	_expect(s.remove_face(), "the suction cup lifts the cracked glass")
	_expect(not s.insert_battery() and not s.place_shield() and not s.clip("r0"), "nothing goes back before it has come out")
	_expect(_until(s, "unclip_ribbons"), "a full gadget reaches the ribbons")
	_expect(not s.lift_shield(), "the shield waits until the ribbons are unclipped")
	_expect(_until(s, "swap_parts"), "a full gadget reaches the parts")
	s.remove_broken("fuse")
	_expect(s.place_good("fuse", "slot_a"), "a keyed part drops into its socket")
	_expect(not s.installed["fuse"], "a keyed part lands loose")
	_expect(not s.seat_part("fuse"), "a keyed part cannot be pressed in the wrong way round")
	_expect(s.rotate_part("fuse") and s.seat_part("fuse"), "turning a keyed part lines it up so it seats")
	s.pick_tool("hand")
	_expect(not s.solder("j0"), "a joint needs the soldering iron")
	s.pick_tool("iron")
	_expect(s.solder("j0"), "the iron fixes the joint")
	_expect(_until(s, "shield_on"), "a full gadget reaches reassembly")
	_expect(not s.insert_battery() and not s.clip("r0") and not s.close_shell(), "reassembly waits for the shield")
	_expect(s.place_shield(), "the shield goes back first")
	_expect(s.reset_parts() == "sealed", "parts under a replaced shield stay sealed")
	_expect(not s.insert_battery(), "the battery waits for the ribbons")
	_expect(s.clip("r0") and s.clip("r1") and s.insert_battery(), "ribbons then battery go back in order")
	_expect(not s.place_face(), "the glass waits for the lid and screws")
	var guard := 0
	while not s.is_complete() and guard < 60:
		guard += 1
		RepairBoard.apply_hint(s)
	_expect(s.face_in and s.is_complete(), "a full gadget powers on with new glass")
	_expect(RepairSession.tools_needed(full).has("iron") and RepairSession.tools_needed(full).has("suction"), "a full gadget needs the iron and the suction cup")
	var bad: Dictionary = full.duplicate(true)
	bad["ribbons"] = ["r0", "r9"]
	bad["solder"] = ["j7"]
	bad["face"] = {"id": "glass", "name": "Glass", "style": "hologram"}
	_expect(RepairBoard.validate(bad, layout).size() >= 3, "the validator rejects unknown latches, joints and glass styles")


func _tools_and_faults(devices: Array, steps: Array) -> void:
	var mixed: Dictionary = {}
	var decoy: Dictionary = {}
	for device in devices:
		if not device.get("screw_heads", {}).is_empty():
			mixed = device
		if device.has("healthy") and decoy.is_empty():
			decoy = device
	_expect(not mixed.is_empty(), "at least one gadget mixes Phillips and Torx screws")
	_expect(not decoy.is_empty(), "at least one gadget hides its fault next to a healthy part")
	if mixed.is_empty() or decoy.is_empty():
		return

	# Wrong driver is refused; the right one works.
	var s = RepairSession.new(mixed, steps)
	var odd := str(mixed["screw_heads"].keys()[0])
	var odd_head: String = s.screw_head(odd)
	var other_head := "phillips" if odd_head == "torx" else "torx"
	s.pick_tool(other_head)
	_expect(not s.unscrew(odd), "%s screw %s refuses the %s driver" % [mixed["id"], odd, other_head])
	s.pick_tool(odd_head)
	_expect(s.unscrew(odd), "%s screw %s turns with the %s driver" % [mixed["id"], odd, odd_head])
	_expect(not s.pick_tool("hammer"), "there is no hammer on a cozy bench")

	# Lid needs the pry tool; probe needs the tester.
	var d = RepairSession.new(decoy, steps)
	_expect(_until(d, "open_shell"), "%s reaches the lid" % decoy["id"])
	d.pick_tool("hand")
	_expect(not d.open_shell(), "%s lid stays shut without the pry tool" % decoy["id"])
	d.pick_tool("pry")
	_expect(d.open_shell(), "%s lid pries open" % decoy["id"])
	_expect(_until(d, "diagnose"), "%s reaches the test step" % decoy["id"])
	var healthy_slot := str(decoy["healthy"]["slot"])
	var faulty_slot := str(decoy["parts"][0]["slot"])
	d.pick_tool("hand")
	_expect(d.probe(faulty_slot) == "", "%s cannot test a part by hand" % decoy["id"])
	d.pick_tool("probe")
	_expect(d.probe(faulty_slot) == "dead", "%s tester reads the broken part as dead" % decoy["id"])
	_expect(d.current_step() == "diagnose", "%s still needs the other part tested" % decoy["id"])
	_expect(d.probe(healthy_slot) == "ok", "%s tester reads the healthy part as fine" % decoy["id"])
	_expect(d.current_step() == "swap_parts", "%s moves on once every part is tested" % decoy["id"])
	_expect(not d.remove_broken(str(decoy["healthy"]["id"])), "%s healthy part cannot be pulled" % decoy["id"])

	# Stars: three for a clean run, one off for Hint, one off for three slips, never below one.
	var st = RepairSession.new(decoy, steps)
	_expect(st.stars() == 3, "a clean repair earns three stars")
	st.note_hint()
	_expect(st.stars() == 2, "using Hint costs one star")
	st.note_slip()
	st.note_slip()
	_expect(st.stars() == 2, "two slips are free")
	st.note_slip()
	_expect(st.stars() == 1, "three slips cost a star")
	for i in 10:
		st.note_slip()
	_expect(st.stars() == 1, "a repair never earns fewer than one star")


func _variety(devices: Array) -> void:
	var counts := {}
	var heads := {}
	for device in devices:
		counts[device.get("screws", []).size()] = true
		heads[str(device.get("screw_head", "phillips"))] = true
	_expect(counts.size() >= 4, "gadgets use at least four different screw counts")
	_expect(heads.size() == 2, "gadgets use both Phillips and Torx heads")


func _targets_ok(device: Dictionary, layout: Dictionary, session, label: String) -> bool:
	var targets: Array = RepairBoard.targets_for(device, layout, session)
	if targets.is_empty():
		return _expect(false, "%s has no grabbable target" % label)
	var playfield: Rect2 = Reach.rect(layout["playfield"])
	var min_side := float(layout["min_hit"])
	var clear_top := float(layout["ui_clear_top"])
	var hint := str(session.hint().get("target", ""))
	var hint_found := false
	for i in targets.size():
		var rect: Rect2 = targets[i]["rect"]
		var target_id := str(targets[i]["id"])
		if target_id == hint:
			hint_found = true
		if not Reach.inside(rect, playfield) or not Reach.big_enough(rect, min_side) or rect.position.y < clear_top:
			return _expect(false, "%s target %s is outside the reachable bench" % [label, target_id])
		if Reach.hit_id(rect.get_center(), targets) != target_id:
			return _expect(false, "%s target %s is covered by another part" % [label, target_id])
		for j in range(i + 1, targets.size()):
			if Reach.overlap_area(rect, targets[j]["rect"]) > 1.0:
				return _expect(false, "%s targets overlap" % label)
	return _expect(hint_found, "%s hint %s is something the player can touch" % [label, hint])


func _until(session, step: String) -> bool:
	var guard := 0
	while session.current_step() != step and not session.is_complete() and guard < 160:
		guard += 1
		if not RepairBoard.apply_hint(session):
			return false
	return session.current_step() == step


func _geometry(layout: Dictionary) -> void:
	var playfield: Rect2 = Reach.rect(layout["playfield"])
	var slot: Rect2 = Reach.rect(layout["slots"]["slot_a"])
	var snapped: Vector2 = Reach.clamp_top_left(Vector2(-800, 5000), Vector2(160, 150), playfield)
	var parked := Rect2(snapped, Vector2(160, 150))
	_expect(Reach.inside(parked, playfield), "a dragged part is clamped onto the playfield")
	_expect(Reach.snaps(slot.get_center(), slot, float(layout["snap_distance"]), float(layout["snap_slop"])), "a part on its slot snaps")
	var near := slot.position + Vector2(-20, slot.size.y * 0.5)
	_expect(Reach.snaps(near, slot, float(layout["snap_distance"]), float(layout["snap_slop"])), "a part near its slot snaps")
	_expect(not Reach.snaps(Vector2(1200, 40), slot, float(layout["snap_distance"]), float(layout["snap_slop"])), "a part across the bench does not snap")


func _billing() -> void:
	var billing = BillingService.new()
	var ids := {}
	for product in billing.list_products():
		var product_id := str(product.get("id", ""))
		ids[product_id] = true
		var result: Dictionary = billing.purchase(product_id)
		_expect(result.get("charged", true) == false, "%s purchase charges nothing" % product_id)
		_expect(result.get("ok", true) == false, "%s purchase is not a completed sale" % product_id)
		_expect(str(result.get("message", "")).find("Coming soon") >= 0, "%s says coming soon" % product_id)
	_expect(ids.has("remove_ads") and ids.has("device_pack") and ids.has("skin_pack"), "shop lists the three placeholder products")
	var unknown: Dictionary = billing.purchase("not_a_product")
	_expect(unknown.get("charged", true) == false, "unknown product charges nothing")
	billing.free()


func _progress() -> void:
	var path := "user://cozy_bench_test_progress.json"
	if FileAccess.file_exists(path):
		DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var store = ProgressStore.new()
	store.path = path
	store.load_data()
	_expect(not store.is_complete("lumen_pocket"), "a fresh save has no completed gadgets")
	store.mark_complete("lumen_pocket", 2)
	store.mark_complete("lumen_pocket", 1)
	store.muted = true
	store.intro_seen = true
	store.save_data()
	var loaded = ProgressStore.new()
	loaded.path = path
	loaded.load_data()
	_expect(loaded.is_complete("lumen_pocket"), "autosave keeps a repaired gadget")
	_expect(not loaded.is_complete("nook_pad"), "autosave does not mark every gadget repaired")
	_expect(loaded.muted, "settings are saved with progress")
	_expect(loaded.intro_seen, "the how-to card is only shown once")
	_expect(loaded.stars_for("lumen_pocket") == 2, "best stars are saved and a worse replay keeps them")
	_expect(not FileAccess.file_exists(path + ".tmp"), "saving leaves no temporary file behind")
	_expect(ProjectSettings.get_setting("application/config/quit_on_go_back") == false, "Android Back steps back a screen instead of quitting")
	store.free()
	loaded.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))


func _no_brands_or_ads() -> void:
	var dir := DirAccess.open("res://data/devices")
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if file_name.ends_with(".json"):
			var text := FileAccess.get_file_as_string("res://data/devices/%s" % file_name).to_lower()
			for word in BANNED:
				if text.find(word) >= 0:
					_expect(false, "%s mentions %s" % [file_name, word])
		file_name = dir.get_next()
	dir.list_dir_end()
	var repair := FileAccess.get_file_as_string("res://scripts/repair_view.gd").to_lower()
	_expect(repair.find("mark_complete") >= 0, "finishing a repair autosaves")
	_expect(repair.find("purchase") < 0, "the repair screen does not open the shop")
	for bad in ["admob", "interstitial", "bannerad", "unityads"]:
		_expect(repair.find(bad) < 0, "repair screen has no %s hook" % bad)
	var shop := FileAccess.get_file_as_string("res://scripts/shell.gd")
	_expect(shop.find("Coming soon") >= 0, "shop buttons are marked coming soon")


func _stories(devices: Array) -> void:
	_expect(_compiles("res://scripts/story_scene.gd"), "thank-you scene compiles")
	var code := FileAccess.get_file_as_string("res://scripts/repair_view.gd")
	for device in devices:
		var owner: Dictionary = device.get("owner", {})
		_expect(not owner.is_empty(), "%s arrives with an owner note" % device["id"])
		# Story text must live in the data files, not the code.
		for key in ["note", "problem", "thanks"]:
			var line := str(owner.get(key, "")).split("\n")[0]
			_expect(line.length() > 8 and code.find(line) < 0, "%s %s text is data, not code" % [device["id"], key])
	var gloomy: Dictionary = _synthetic(false)
	gloomy["owner"]["note"] = "It was so sad.\nI cried.\nThen a ghost came.\nThe end."
	var errors := RepairBoard.validate(gloomy, DataBank.load_layout())
	_expect(errors.size() >= 3, "the validator rejects long or gloomy owner notes")
	var silent: Dictionary = _synthetic(false)
	silent.erase("owner")
	_expect(not RepairBoard.validate(silent, DataBank.load_layout()).is_empty(), "the validator requires an owner story")
	var names := {}
	for device in devices:
		names[str(device["owner"].get("name", ""))] = true
	_expect(names.size() == devices.size(), "every gadget has a different owner")


func _synthetic(with_sticker: bool) -> Dictionary:
	var device := {
		"id": "spark_test_badge" if with_sticker else "spark_test",
		"order": 99,
		"name": "Spark Test",
		"kind": "handheld",
		"flavor": "A bench fixture for the shared steps.",
		"palette": {"body": "c4894f", "accent": "f2cc8f", "screen": "2f3d4c"},
		"screws": ["s0"],
		"grime": ["g0"],
		"parts": [{"id": "fuse", "name": "Fuse", "slot": "slot_a"}],
	}
	device["owner"] = {
		"name": "Test Pal", "color": "7d9a78", "note": "A friendly test note.",
		"problem": "It will not turn on.", "thanks": "Thanks!",
		"scene": {"place": "room", "time": "day", "fx": "sparkles"},
	}
	if with_sticker:
		device["sticker"] = {"id": "spark_dot", "name": "Spark Dot", "slot": "slot_sticker"}
	return device


func _compiles(path: String) -> bool:
	var script = load(path)
	return script is GDScript and (script as GDScript).can_instantiate()


func _expect(ok: bool, message: String) -> bool:
	if ok:
		print("PASS %s" % message)
		return true
	failures += 1
	print("FAIL %s" % message)
	push_error(message)
	return false
