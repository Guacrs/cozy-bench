extends RefCounted

const DataBank = preload("res://scripts/data_bank.gd")
const Reach = preload("res://scripts/reach.gd")
const RepairSession = preload("res://scripts/repair_session.gd")
const RepairBoard = preload("res://scripts/repair_board.gd")
const ProgressStore = preload("res://scripts/progress_store.gd")
const BillingService = preload("res://scripts/placeholder_billing.gd")
const Workshop = preload("res://scripts/workshop.gd")
const Bench3D = preload("res://scripts/bench3d.gd")
const View3D = preload("res://scripts/repair_view_3d.gd")
const CleanStage = preload("res://scripts/clean_stage.gd")
const TraceStage = preload("res://scripts/trace_stage.gd")
const BarleyArt = preload("res://scripts/barley_art.gd")
const MatParts = preload("res://scripts/mat_parts.gd")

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
	_expect(devices.size() == 16, "catalog has 16 gadgets, found %d" % devices.size())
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
	_days_and_shop(devices)
	_bench3d(devices, steps)
	_toaster(devices, steps)
	_clean_and_trace(devices, steps)
	_barley_scatter(devices)
	_barley_in_place(devices, steps)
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
	for part in device.get("clean_parts", []):
		ids.append("grime_%s" % part.get("id", ""))
	var trace_lines: Array = device.get("traces", {}).get("lines", []) if device.get("traces", {}) is Dictionary else []
	for index in trace_lines.size():
		ids.append("line_%d" % index)
	for slot in ["slot_a", "slot_b", "slot_sticker"]:
		ids.append("probe_%s" % slot)
	for part in device.get("parts", []):
		for verb in ["broken", "good", "turn", "seat"]:
			ids.append("%s_%s" % [verb, part["id"]])
	for id in ["r0", "r1"]:
		ids.append("ribbon_%s" % id)
	for id in ["j0", "j1"]:
		ids.append("joint_%s" % id)
	for id in MatParts.panel_ids(device):
		ids.append("lift_%s" % id)
		ids.append("panel_%s" % id)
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
	full["traces"] = _sample_traces()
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
	var crowded: Dictionary = full.duplicate(true)
	crowded["traces"] = _sample_traces()
	crowded["traces"]["joints"]["b"] = [140, 310]
	_expect(not RepairBoard.validate(crowded, layout).is_empty(), "the validator rejects joints closer than 72 px")
	var broken_line: Dictionary = full.duplicate(true)
	broken_line["traces"] = _sample_traces()
	broken_line["traces"]["lines"] = [["a", "missing"]]
	_expect(not RepairBoard.validate(broken_line, layout).is_empty(), "the validator rejects a line that is not traceable")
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
	_expect(repair.find("finish_repair") >= 0, "finishing a repair autosaves and pays coins")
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


func _days_and_shop(devices: Array) -> void:
	var shop := Workshop.load_shop()
	for err in Workshop.validate(shop, devices):
		_expect(false, "shop.json: %s" % err)
	_expect(Workshop.validate(shop, devices).is_empty(), "shop data is valid and sells every tool a gadget needs")
	var days := Workshop.days(devices)
	_expect(days.size() >= 5, "gadgets arrive over at least five days")
	for day in days:
		var n := Workshop.devices_on(devices, day).size()
		_expect(n >= 2 and n <= 3, "day %d brings 2 or 3 gadgets (found %d)" % [day, n])
	_expect(Workshop.day_of(devices[0]) == 1 and str(devices[0]["id"]) == "morning_toaster", "the toaster is the first job on day 1")
	for device in Workshop.devices_on(devices, 1):
		_expect(Workshop.missing_tools(device, {}).is_empty(), "%s on day 1 needs no shop tools" % device["id"])
	_expect(Workshop.open_days(devices, {}) == [1], "only day 1 is open on a fresh save")
	var kinds := {}
	for device in devices:
		kinds[str(device.get("kind", ""))] = true
	_expect(kinds.size() >= 8, "gadgets come in at least eight shapes")
	var stores := {}
	for device in devices:
		for tool in Workshop.missing_tools(device, {}):
			stores[tool] = true
	_expect(stores.has("iron") and stores.has("suction"), "the iron and the suction cup unlock new repair types")

	# Economy: a player who only ever earns one star and buys tools only when a
	# gadget needs one can always afford it, without any replays.
	var completed := {}
	var owned := {}
	var coins := 0
	var replays_needed := 0
	var guard := 0
	while completed.size() < devices.size() and guard < 200:
		guard += 1
		var progressed := false
		for device in devices:
			var id := str(device["id"])
			if completed.has(id) or not Workshop.is_open(device, devices, completed):
				continue
			for tool in Workshop.missing_tools(device, owned):
				var price := int(Workshop.item(shop, tool).get("price", 0))
				if coins >= price:
					coins -= price
					owned[tool] = true
			if Workshop.missing_tools(device, owned).is_empty():
				coins += Workshop.coins_for(shop, true, 1, 0)
				completed[id] = true
				progressed = true
		if not progressed:
			replays_needed += 1
			coins += Workshop.coins_for(shop, false, 1, 1)
	_expect(completed.size() == devices.size(), "every gadget can be finished on one-star repairs")
	_expect(replays_needed == 0, "one-star repairs alone pay for every tool when it's needed (replays needed: %d)" % replays_needed)
	_expect(Workshop.coins_for(shop, false, 1, 3) > 0, "a replay always earns some coins, so nobody is stuck short of a tool")
	_expect(Workshop.coins_for(shop, true, 3, 0) > Workshop.coins_for(shop, true, 1, 0), "more stars earn more coins")

	# Buying and saving.
	var path := "user://cozy_bench_test_shop.json"
	var store = ProgressStore.new()
	store.path = path
	store.load_data()
	var iron := Workshop.item(shop, "iron")
	_expect(not store.buy(iron), "the iron cannot be bought with no coins")
	_expect(store.finish_repair("lumen_pocket", 3, shop) == Workshop.coins_for(shop, true, 3, 0), "a first fix pays coins")
	_expect(store.finish_repair("lumen_pocket", 3, shop) == Workshop.coins_for(shop, false, 3, 3), "a replay pays a little")
	store.coins = 200
	_expect(store.buy(iron) and store.has_tool("iron") and store.coins == 200 - int(iron["price"]), "buying the iron spends coins and puts it on the rack")
	_expect(not store.buy(iron), "a tool is only bought once")
	var lamp := Workshop.item(shop, "lamp_mint")
	_expect(store.buy(lamp) and store.decor.get("lamp", "") == "lamp_mint", "a bought lamp goes straight onto the bench")
	store.toggle_decor(lamp)
	_expect(not store.decor.has("lamp"), "a decoration can be put away")
	store.toggle_decor(lamp)
	var loaded = ProgressStore.new()
	loaded.path = path
	loaded.load_data()
	_expect(loaded.coins == store.coins and loaded.has_tool("iron") and loaded.decor.get("lamp", "") == "lamp_mint", "coins, tools and decorations are saved")
	_expect(not FileAccess.file_exists(path + ".tmp"), "shop saves leave no temporary file behind")
	store.free()
	loaded.free()
	DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
	var smoke := FileAccess.get_file_as_string("res://ci/emulator_smoke.sh")
	_expect(smoke.find("devices=%d" % devices.size()) >= 0, "the emulator smoke test expects %d gadgets" % devices.size())


## The 3D bench: face math, hidden screws, the validator, and that following the
## on-screen turn arrow always brings every piece around to the player.
func _bench3d(devices: Array, steps: Array) -> void:
	_expect(_compiles("res://scripts/repair_view_3d.gd"), "3D repair view compiles")
	_expect(_compiles("res://scripts/gadget_model.gd"), "3D gadget model compiles")
	_expect(str(devices[0].get("id", "")) == "morning_toaster" and Bench3D.is_glb(devices[0]), "the first repair is the toaster model")
	var view = load("res://scripts/repair_view.gd")
	_expect(view.twist_gain("unscrew", -0.5) > 0.0 and view.twist_gain("unscrew", 0.5) < 0.0, "screws loosen counterclockwise (lefty-loosey)")
	_expect(view.twist_gain("rescrew", 0.5) > 0.0 and view.twist_gain("rescrew", -0.5) < 0.0, "screws tighten clockwise (righty-tighty)")
	for face in Bench3D.FACES:
		var n: Vector3 = Bench3D.showcase(face) * Bench3D.normal_of(face)
		_expect(n.distance_to(Vector3(0, 0, 1)) < 0.001, "turning the %s face up points it at the camera" % face)
	var modeled := 0
	for device in devices:
		if not Bench3D.has_model(device):
			continue
		modeled += 1
		var label := str(device["id"])
		var errors := Bench3D.validate(device, steps)
		for err in errors:
			_expect(false, "%s 3D model: %s" % [label, err])
		_expect(errors.is_empty(), "%s 3D model is valid, reachable and 72 px once turned" % label)
		var session = RepairSession.new(device, steps)
		var hidden := 0
		for t in Bench3D.targets(device, session, Bench3D.rest(), {}):
			if not t["visible"]:
				hidden += 1
		_expect(hidden > 0, "%s hides some screws as it arrives, so it has to be turned" % label)
		# Follow the guide's arrow from the front for every screw: it must always get there.
		for raw in device.get("screws", []):
			var sid := "screw_%s" % str(raw)
			var o := Bench3D.rest()
			var reached := false
			for i in 80:
				var t := Bench3D.find(Bench3D.targets(device, session, o, {}), sid)
				if t["visible"] and Bench3D.VIEW.grow(-float(t["radius"])).has_point(t["center"]):
					reached = true
					break
				o = Bench3D.spin(o, View3D.turn_direction(o, t["normal"], t["local"]) * 40.0)
			_expect(reached, "%s: the turn arrow leads to %s" % [label, sid])
		if Bench3D.is_glb(device):
			continue
		# Inside pieces stay out of reach until the cover is off.
		var opened = RepairSession.new(device, steps)
		while opened.current_step() != "clean" and not opened.is_complete():
			RepairBoard.apply_hint(opened)
		var back := Bench3D.showcase("back")
		var seen := Bench3D.targets(device, opened, back, {})
		_expect(not seen.is_empty() and seen.all(func(t): return t["visible"]), "%s dust shows from the back once the cover is off" % label)
		_expect(Bench3D.hit(seen, seen[0]["center"]).get("id", "") == seen[0]["id"], "%s dust can be touched where it is drawn" % label)
	_expect(modeled == 1, "the toaster is the one shipped 3D gadget")
	var fixture = DataBank.read_json("res://tests/fixture_model.json")
	_expect(fixture is Dictionary and Bench3D.has_model(fixture), "a modeled fixture still exercises the 3D bench")
	if fixture is Dictionary:
		var ferr := Bench3D.validate(fixture, steps)
		for err in ferr:
			_expect(false, "fixture 3D model: %s" % err)
		_expect(ferr.is_empty(), "the 3D validator still accepts a sound model")
		devices = devices.duplicate()
		devices.append(fixture)

	# The validator catches broken models. The painted tutorial has no mesh,
	# so these cases use the fixture.
	var base: Dictionary = fixture if fixture is Dictionary else {}
	var bad := base.duplicate(true)
	bad["model"]["screws"]["s0"]["at"] = [3.0, 0.0]
	_expect(not Bench3D.validate(bad, steps).is_empty(), "the validator rejects a screw off the edge")
	bad = base.duplicate(true)
	for key in bad["model"]["screws"].keys():
		bad["model"]["screws"][key]["face"] = "back"
	_expect(not Bench3D.validate(bad, steps).is_empty(), "the validator wants screws on more than one side")
	bad = base.duplicate(true)
	bad["model"]["screws"]["s1"]["at"] = [-1.3, 0.65]
	_expect(not Bench3D.validate(bad, steps).is_empty(), "the validator rejects overlapping screws")
	bad = base.duplicate(true)
	bad["model"]["inside"].erase("g1")
	_expect(not Bench3D.validate(bad, steps).is_empty(), "the validator rejects dust with no spot inside")
	bad = base.duplicate(true)
	bad["battery"] = {"id": "cell", "name": "Cell"}
	_expect(not Bench3D.validate(bad, steps).is_empty(), "the validator rejects layers the 3D bench can't show yet")
	bad = base.duplicate(true)
	bad["model"]["size"] = [0.6, 0.5, 0.3]
	_expect(not Bench3D.validate(bad, steps).is_empty(), "the validator rejects a model too small for its screws")


func _sample_traces() -> Dictionary:
	return {
		"joints": {
			"a": [110, 310], "b": [310, 310], "c": [510, 310],
			"d": [170, 510], "e": [370, 510], "f": [570, 510],
		},
		"lines": [["a", "b"], ["b", "c"], ["d", "e"], ["e", "f"], ["a", "d"], ["b", "e"]],
	}


## The toaster: take-apart in the model order, cleaning swaps the albedo,
## and the pieces go back in a valid order that is not only the hint order.
func _toaster(devices: Array, steps: Array) -> void:
	var device: Dictionary = {}
	for entry in devices:
		if str(entry.get("id", "")) == "morning_toaster":
			device = entry
	_expect(not device.is_empty(), "the toaster is in the catalog")
	if device.is_empty():
		return
	_expect(int(device.get("order", 99)) == 0 and int(device.get("day", 0)) == 1, "a new game's first job is the toaster")
	var barley: Dictionary = {}
	for entry in devices:
		if str(entry.get("id", "")) == "barley_brick":
			barley = entry
	_expect(not Bench3D.has_model(barley) and int(barley.get("order", 0)) == 1, "Barley Brick stays the painted day-1 tutorial")
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	_expect(preset.find("assets/models/toaster/*.png.bin") >= 0, "the Android export packs the toaster PNG sidecars")
	var glb := FileAccess.get_file_as_bytes(str(device["model"]["glb"]))
	_expect(glb.size() > 64 and glb.slice(0, 4).get_string_from_ascii() == "glTF", "the toaster model is a binary glTF")
	var json_chunk := glb.slice(20, 20 + glb.decode_u32(12)).get_string_from_utf8()
	_expect(json_chunk.find("\"images\"") < 0, "the toaster glTF does not embed a second copy of the textures")
	for key in device["model"]["textures"].keys():
		var raw := FileAccess.get_file_as_bytes(str(device["model"]["textures"][key]))
		var image := Image.new()
		_expect(raw.size() > 8 and raw[0] == 0x89 and raw[1] == 0x50 and image.load_png_from_buffer(raw) == OK, "toaster %s sidecar is a real PNG" % key)
	var GadgetModel = load("res://scripts/gadget_model.gd")
	var model = GadgetModel.new()
	model.build(device)
	var names := ["toaster_shell", "toaster_base_plate", "toaster_top_trim", "toaster_crumb_tray", "toaster_lever", "toaster_knob", "toaster_button_panel", "toaster_heating_element", "toaster_bread_carriage", "toaster_cord", "toaster_screw_s0", "toaster_screw_s1", "toaster_screw_s2", "toaster_screw_s3"]
	for node_name in names:
		_expect(model.broken_nodes.has(node_name), "the toaster keeps the %s pivot" % node_name)
	_expect(model.fixed_nodes.has("toaster_lever") and model.fixed_nodes.has("toaster_knob") and model.fixed_nodes.has("toaster_cord"), "the fixed lever, knob and cord are loaded")
	_expect(model.dirty_tex != null and model.body_mat.albedo_texture == model.dirty_tex, "the toaster starts on the dirty albedo")
	var blocked = RepairSession.new(device, steps)
	_expect(_until(blocked, "open_shell"), "the toaster reaches take-apart")
	blocked.pick_tool("pry")
	_expect(not blocked.lift_panel("shell"), "the shell cannot come off before the base, tray and cord")
	_expect(blocked.lift_panel("knob"), "the knob can come off at any time")
	var apart = RepairSession.new(device, steps)
	_expect(_until(apart, "open_shell"), "a fresh toaster reaches take-apart")
	apart.pick_tool("pry")
	for piece_id in ["base_plate", "crumb_tray", "cord", "shell", "top_trim", "lever", "bread_carriage", "heating_element", "knob", "button_panel"]:
		_expect(apart.lift_panel(piece_id), "the toaster's %s comes off in order" % piece_id)
	_expect(apart.shell_open, "the toaster is fully apart")
	_expect(apart.current_step() == "clean", "cleaning comes after the toaster is apart")
	apart.pick_tool("hand")
	_expect(not apart.clean("shell"), "the shell is not wiped with a bare hand")
	apart.pick_tool("sponge")
	for part in device.get("clean_parts", []):
		_expect(apart.clean(str(part.get("id", ""))), "the sponge cleans the %s" % part.get("id", ""))
	_expect(apart.current_step() != "clean", "the toaster leaves cleaning once every piece is wiped")
	model.sync(apart, {}, {}, {}, {}, false, 0.016, 1.0)
	_expect(model.using_clean_albedo and model.body_mat.albedo_texture == model.clean_tex, "cleaning swaps the dirty albedo for the clean one")
	var dirty_px: Color = model.dirty_tex.get_image().get_pixel(400, 400)
	var clean_px: Color = model.clean_tex.get_image().get_pixel(400, 400)
	_expect(dirty_px != clean_px, "the clean albedo is a different painting")
	_expect(_until(apart, "close_shell"), "the toaster reaches reassembly")
	var guard := 0
	while apart.current_step() == "close_shell" and guard < 20:
		guard += 1
		var ready: Array = MatParts.returnable(apart)
		if ready.is_empty():
			break
		var pick: Dictionary = ready[ready.size() - 1]
		if not apart.return_panel(str(pick.get("id", ""))):
			break
	_expect(apart.shell_closed, "the toaster goes back together in a valid order that is not only the hint")
	_expect(_until(apart, "power_on") and apart.power_on(), "the reassembled toaster powers on")
	model.sync(apart, {}, {}, {}, {}, false, 0.016, 1.0)
	_expect(model.fixed_nodes["toaster_lever"].visible and not model.broken_nodes["toaster_lever"].visible, "the bent lever is replaced by the fixed one")
	_expect(model.fixed_nodes["toaster_knob"].visible and not model.broken_nodes["toaster_knob"].visible, "the loose knob is replaced by the fixed one")
	_expect(model.fixed_nodes["toaster_cord"].visible and not model.broken_nodes["toaster_cord"].visible, "the frayed cord comes back mended")
	model.free()


func _clean_and_trace(devices: Array, steps: Array) -> void:
	_made_up_pieces(devices)
	var session = RepairSession.new(devices[0], steps)
	while session.current_step() != "clean" and not session.is_complete():
		RepairBoard.apply_hint(session)
	_expect(session.current_step() == "clean", "a repair reaches the cleaning close-up")
	var piece_id := session.next_clean_id()
	var stage = CleanStage.new()
	var wrong := "spray" if session.clean_tool(piece_id) == "sponge" else "sponge"
	session.pick_tool(wrong)
	var note := str(stage.pointer_down(session, CleanStage.PART.get_center()))
	_expect(note != "" and not session.grime_done[piece_id], "the wrong cleaner does not wipe the piece")
	session.pick_tool(session.clean_tool(piece_id))
	_scrub_mask(stage, session)
	_expect(bool(session.grime_done[piece_id]), "scrubbing it clean finishes the piece")

	var soldered: Dictionary = {}
	for item in devices:
		if not item.get("solder", []).is_empty():
			soldered = item
			break
	_expect(not soldered.is_empty(), "some gadget has a board to trace")
	if soldered.is_empty():
		return
	var board = RepairSession.new(soldered, steps)
	while board.current_step() != "solder" and not board.is_complete():
		RepairBoard.apply_hint(board)
	_expect(board.has_traces() and board.current_step() == "solder", "the solder step is the trace board")
	board.pick_tool("hand")
	_expect(not board.finish_line(0), "a line needs the iron")
	_expect(board.skip_traces() and board.current_step() != "solder", "Skip finishes the board with any tool")
	var again = RepairSession.new(soldered, steps)
	while again.current_step() != "solder" and not again.is_complete():
		RepairBoard.apply_hint(again)
	again.pick_tool("iron")
	_expect(again.finish_line(0), "the iron finishes a line")
	TraceStage.new().lift()
	_expect(bool(again.lines_done["0"]), "lifting a finger leaves a finished line done")


func _scrub_mask(stage, session) -> void:
	var rect := CleanStage.PART
	var top := rect.position.y + 8.0
	var bot := rect.end.y - 8.0
	var left := rect.position.x + 8.0
	var right := rect.end.x - 8.0
	var first := true
	for row in 8:
		var y := top + (bot - top) * float(row) / 7.0
		var from_x := left if row % 2 == 0 else right
		var to_x := right if row % 2 == 0 else left
		for k in 6:
			var point := Vector2(lerpf(from_x, to_x, float(k) / 5.0), y)
			if first:
				stage.pointer_down(session, point)
				first = false
			else:
				stage.pointer_move(session, point)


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
		"clean_parts": [
			{"id": "case", "name": "Case", "tool": "sponge", "shape": "shell", "clean": "c4894f"},
			{"id": "window", "name": "Window", "tool": "spray", "shape": "glass", "clean": "d7e8f5"},
		],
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


## A 3D gadget only lays out pieces its model really loses. A made-up piece on
## the mat, or one placed under the 3D gadget, is caught by the validator.
func _made_up_pieces(devices: Array) -> void:
	var layout := DataBank.load_layout()
	var fixture = DataBank.read_json("res://tests/fixture_model.json")
	if fixture is Dictionary:
		devices = devices.duplicate()
		devices.append(fixture)
	for device in devices:
		if not (device.get("model", null) is Dictionary):
			continue
		_expect(RepairBoard.validate(device, layout).is_empty(), "%s lays out only its model's own pieces" % device["id"])
		var invented: Dictionary = device.duplicate(true)
		invented["mat_parts"].append({"id": "lens", "name": "Lens", "shape": "lens", "role": "panel", "color": "c9d6ee", "slot": {"x": 40, "y": 880, "w": 120, "h": 120}})
		_expect(not RepairBoard.validate(invented, layout).is_empty(), "the validator rejects a mat piece the 3D model can't take off")
		var hidden: Dictionary = device.duplicate(true)
		for part in hidden["mat_parts"]:
			if str(part.get("role", "")) == "panel":
				part["slot"]["y"] = 300
		_expect(not RepairBoard.validate(hidden, layout).is_empty(), "the validator rejects a mat spot under the 3D gadget")
		var ghost: Dictionary = device.duplicate(true)
		ghost["clean_parts"].append({"id": "shell_l", "name": "Left Shell", "tool": "sponge", "shape": "shell", "clean": "e07a5f"})
		_expect(not RepairBoard.validate(ghost, layout).is_empty(), "the validator rejects cleaning a piece that never comes off")


## The Barley Brick's parts land in one seeded ring: on the painted mat, clear of
## the console and of each other, with the screws in the bottom-right dish.
## The open shell is empty, so a removed part is only visible on the mat.
func _barley_scatter(devices: Array) -> void:
	var device: Dictionary = {}
	for entry in devices:
		if str(entry.get("id", "")) == "barley_brick":
			device = entry
	_expect(not device.is_empty(), "the barley brick is in the catalog")
	if device.is_empty():
		return
	var bench := Image.new()
	_expect(bench.load("res://art/barley/bench_bg.png") == OK, "the painted bench loads for the mat check")
	var shell := Image.new()
	_expect(shell.load("res://art/barley/part_open_body.png") == OK, "the open shell painting loads")
	_expect(_mostly_mat(bench, BarleyArt.CONSOLE.grow(12)), "the console sits fully on the mat with margin around it")
	var spots: Array = []
	var dish := Rect2()
	for part in device.get("mat_parts", []):
		var pid := str(part.get("id", ""))
		var spot := MatParts.rect_of(part)
		_expect(MatParts.MAT.encloses(spot), "barley %s stays inside the mat" % pid)
		_expect(Reach.big_enough(spot, 72), "barley %s stays at least 72 px" % pid)
		_expect(_mostly_mat(bench, spot), "barley %s lands on the painted mat" % pid)
		_expect(Reach.overlap_area(spot, BarleyArt.CONSOLE) <= 1.0, "barley %s does not touch the console" % pid)
		for screw_id in device.get("screws", []):
			_expect(Reach.overlap_area(spot, BarleyArt.screw_rect(str(screw_id))) <= 1.0, "barley %s clears the screw still on the shell" % pid)
		if str(part.get("role", "")) != "screw":
			var ang := float(BarleyArt.ANGLES.get(pid, 99.0))
			_expect(absf(ang) <= deg_to_rad(15.5), "barley %s is tilted within 15 degrees" % pid)
		else:
			_expect(spot.position.x >= 460.0 and spot.position.y >= 660.0, "barley screw %s sits in the bottom-right dish" % pid)
			dish = spot if dish.size == Vector2.ZERO else dish.merge(spot)
		for other in spots:
			_expect(Reach.overlap_area(spot, other) <= 1.0, "barley %s does not overlap another part" % pid)
		spots.append(spot)
	_expect(dish.size.x < 200.0 and dish.size.y < 200.0 and dish.get_center().x > 500.0, "the four screws share one small dish at the bottom right")
	for id in ["button_coral", "button_mustard"]:
		var size := BarleyArt.mat_sprite_size(id)
		_expect(size == BarleyArt.SIZE[id] and minf(size.x, size.y) >= 40.0, "barley %s is drawn the same size in the console and on the mat" % id)
	_expect(not BarleyArt.shows_part_on_shell(false, false, false), "the closed console does not also draw the loose face parts")
	_expect(BarleyArt.shows_part_on_shell(true, false, false), "a part still fitted is drawn in the open shell")
	_expect(not BarleyArt.shows_part_on_shell(true, true, false), "a part on the mat is not also drawn in the shell")
	_expect(BarleyArt.shows_part_on_shell(true, true, true), "a part put back shows in the shell again")
	_expect(_seat_is_empty(shell, Vector2(229, 131)), "the open shell has no screen painted in")
	_expect(_seat_is_empty(shell, Vector2(110, 310)), "the open shell has no cross pad painted in")
	_expect(_seat_is_empty(shell, Vector2(350, 300)), "the open shell has no coral button painted in")
	_expect(_seat_is_empty(shell, Vector2(420, 260)), "the open shell has no mustard button painted in")
	_expect(_seat_is_empty(shell, Vector2(248, 307)), "the open shell has no board painted in")
	var painted := BarleyArt.texture("bench_bg.png")
	_expect(painted != null and painted.get_width() == 720 and painted.get_height() == 1280, "the bench painting decodes from PNG bytes")
	var raw := FileAccess.get_file_as_bytes("res://art/barley/bench_bg.png.bin")
	var decoded := Image.new()
	_expect(raw.size() > 8 and decoded.load_png_from_buffer(raw) == OK, "the export sidecar is the original PNG, not a ctex")
	var grimy := BarleyArt.texture("part_back_shell_grimy.png")
	_expect(grimy != null and grimy.get_width() > 8, "a grimy part decodes for the wipe")
	var mask := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	mask.fill(Color(1, 1, 1, 1))
	BarleyArt.prepare_wipe("back_cover", mask)
	var preset := FileAccess.get_file_as_string("res://export_presets.cfg")
	_expect(preset.find("art/barley/*.png.bin") >= 0, "the Android export packs the painted PNG sidecars")
	var menu := FileAccess.get_file_as_string("res://scripts/shell.gd")
	_expect(menu.find("paper_style") >= 0, "the front screens use the painted paper cards")


func _mostly_mat(bench: Image, spot: Rect2) -> bool:
	var hit := 0
	var tot := 0
	var y := int(spot.position.y)
	while y < int(spot.end.y):
		var x := int(spot.position.x)
		while x < int(spot.end.x):
			tot += 1
			if _pixel_is_mat(bench.get_pixel(clampi(x, 0, bench.get_width() - 1), clampi(y, 0, bench.get_height() - 1))):
				hit += 1
			x += 8
		y += 8
	return tot > 0 and float(hit) / float(tot) >= 0.9


func _pixel_is_mat(c: Color) -> bool:
	var r := float(c.r8)
	var g := float(c.g8)
	var b := float(c.b8)
	if r > g + 18.0 and r > 90.0:
		return false
	if g < 48.0 or r > 165.0:
		return false
	if g + 10.0 < r:
		return false
	if b > g + 18.0:
		return false
	return true


## A seat filled with case plastic, not a part: cream, and not a button colour.
func _seat_is_empty(shell: Image, at: Vector2) -> bool:
	var c := shell.get_pixel(int(at.x), int(at.y))
	if c.a8 < 200:
		return false
	var r := float(c.r8)
	var g := float(c.g8)
	var b := float(c.b8)
	if r < 150.0 or g < 120.0 or b < 80.0:
		return false
	if r > g + 40.0 and b < 110.0:
		return false
	if g > r + 15.0:
		return false
	return true


## The Barley Brick comes apart the way the real thing would: face down, with
## each piece leaving from where it sits and going back in the reverse order.
func _barley_in_place(devices: Array, steps: Array) -> void:
	var device: Dictionary = {}
	for entry in devices:
		if str(entry.get("id", "")) == "barley_brick":
			device = entry
	if device.is_empty():
		return
	var s = RepairSession.new(device, steps)
	_expect(BarleyArt.side_for(s, false) == "face", "barley arrives face up")
	_expect(BarleyArt.side_for(s, true) == "back", "barley turns face down to be opened")
	# Screws are on the back's corner bosses, clear of the card bay and the battery door.
	var back_parts: Array = []
	for id in BarleyArt.BACK_PARTS:
		back_parts.append(BarleyArt.piece_rect(id))
	for raw in device.get("screws", []):
		var screw := BarleyArt.screw_rect(str(raw))
		_expect(BarleyArt.CONSOLE.has_point(screw.get_center()), "barley screw %s sits on the console" % raw)
		for r in back_parts:
			_expect(Reach.overlap_area(screw.grow(-20), r) <= 1.0, "barley screw %s is clear of the pieces on the back" % raw)
	# Every piece's seat is on the console, and it is drawn the same size there as on the mat.
	for id in BarleyArt.HOME.keys():
		_expect(BarleyArt.CONSOLE.grow(24).has_point(BarleyArt.piece_home(id)), "barley %s has its seat on the console" % id)
		_expect(Reach.big_enough(BarleyArt.piece_rect(id), 72), "barley %s is at least 72 px to touch in the console" % id)
	var shell_size: Vector2 = BarleyArt.SIZE["back_cover"]
	_expect(absf(shell_size.x - BarleyArt.CONSOLE.size.x) < 8.0 and absf(shell_size.y - BarleyArt.CONSOLE.size.y) < 8.0, "the back shell on the mat is the size of the console it came off")
	# Take it apart in order, then check the put-back order is the reverse.
	var lifted: Array = []
	for raw in device.get("screws", []):
		s.pick_tool(s.screw_head(str(raw)))
		s.unscrew(str(raw))
	s.pick_tool("pry")
	var guard := 0
	while str(s.current_step()) == "open_shell" and guard < 20:
		guard += 1
		var nxt: Dictionary = MatParts.next_panel(s)
		if nxt.is_empty():
			break
		var id := str(nxt.get("id", ""))
		var targets: Array = RepairBoard.targets_for(device, DataBank.load_layout(), s)
		_expect(not targets.is_empty() and Rect2(targets[0]["rect"]).has_point(BarleyArt.piece_home(id)), "barley %s is touched where it sits in the console" % id)
		if id == "back_cover":
			_expect(BarleyArt.side_for(s, true) == "back", "the back shell comes off a face-down console")
		s.lift_panel(id)
		lifted.append(id)
	_expect(BarleyArt.side_for(s, true) == "inside", "with the back shell off, the inside of the console shows")
	_expect(lifted.find("back_cover") == BarleyArt.BACK_PARTS.size(), "the card, door and cells come off before the back shell; the board and face parts after")
	while not s.is_complete() and str(s.current_step()) != "close_shell" and guard < 80:
		guard += 1
		RepairBoard.apply_hint(s)
	var returned: Array = []
	while str(s.current_step()) == "close_shell" and guard < 120:
		guard += 1
		var back: Dictionary = MatParts.next_return(s)
		if back.is_empty():
			break
		returned.append(str(back.get("id", "")))
		s.return_panel(str(back.get("id", "")))
	var reversed := lifted.duplicate()
	reversed.reverse()
	_expect(returned == reversed, "barley pieces go back last-off first-on (%s)" % ", ".join(returned))
	while not s.is_complete() and str(s.current_step()) != "power_on" and guard < 160:
		guard += 1
		RepairBoard.apply_hint(s)
	_expect(BarleyArt.side_for(s, true) == "face", "barley turns face up again to power on")
	# The battery contact is tested where it really is: in the back shell's bay on the mat.
	var shell_spot := MatParts.rect_of(MatParts.by_id(device, "back_cover"))
	_expect(shell_spot.has_point(BarleyArt.contact_center(device)), "the battery contact sits in the back shell's bay on the mat")
	var adjusted := BarleyArt.adjust_layout(DataBank.load_layout(), device)
	_expect(Reach.rect(adjusted["slots"]["slot_a"]).get_center().distance_to(BarleyArt.contact_center(device)) < 1.0, "the tester's spot is the battery contact")
	_expect(MatParts.MAT.encloses(Reach.rect(adjusted["tray"]["part0"])) and MatParts.MAT.encloses(Reach.rect(adjusted["tray"]["discard"])), "the spare contact and the old one rest on the mat")
	# The open console looks like the inside of a shell, not like its front: plain
	# plastic where the face painting has its screen and buttons, and dark windows
	# through to the front under each face part.
	var inside := BarleyArt._load_png("barley_inside.png")
	_expect(inside != null, "the inside of the front half is built from the shell painting")
	if inside != null:
		var sc := Vector2(inside.get_width(), inside.get_height()) / BarleyArt.SHELL_PX
		for id in ["screen", "dpad", "button_coral", "button_mustard"]:
			var at: Vector2 = Vector2(BarleyArt.HOME[id]) * sc
			_expect(inside.get_pixelv(Vector2i(at)).get_luminance() < 0.2, "barley %s sits over a window cut through the front half" % id)
		var plain_at := Vector2(258, 300) * sc
		_expect(inside.get_pixelv(Vector2i(plain_at)).get_luminance() > 0.55, "the battery bay of the shell painting is filled in, so the inside is plain plastic")
	_barley_cleaning(device, steps)
	_barley_free_order(device, steps)
	# Cleaning one piece and then another, of a different size, keeps the painted grime.
	var mask := Image.create(8, 8, false, Image.FORMAT_RGBA8)
	mask.fill(Color(1, 1, 1, 1))
	BarleyArt.prepare_wipe("cartridge", mask)
	BarleyArt.prepare_wipe("back_cover", mask)
	var wipe: ImageTexture = BarleyArt._wipe
	var grimy := BarleyArt.texture("part_back_shell_grimy.png")
	_expect(wipe != null and grimy != null and wipe.get_width() == grimy.get_width(), "the painted grime follows each piece's size in the close-up")
	# Menus use the paper card without the leaf and heart, so no text sits on a drawing.
	var plain := Image.new()
	plain = BarleyArt._load_png("ui_paper_plain.png")
	_expect(plain != null and plain.get_width() == 640, "the plain paper card is made from the dialogue card")
	var cells := BarleyArt._load_png("part_cells_clean.png")
	if cells != null:
		var band := cells.get_pixel(int(cells.get_width() * 0.25), int(cells.get_height() * 0.15))
		_expect(not (band.h * 360.0 >= 10.0 and band.h * 360.0 <= 48.0 and band.s > 0.35), "the cells are not in a real battery brand's copper")
	var back := BarleyArt.texture("barley_back.png")
	_expect(back != null and back.get_width() > 300, "the console's back is built from the face-up painting")
	if plain != null and not plain.is_empty():
		for at in [Vector2(85, 345), Vector2(575, 352)]:
			var c := plain.get_pixelv(at)
			_expect(c.r8 + c.g8 + c.b8 > 450, "the plain paper card has no ink at %s" % at)


## A painted piece fills its close-up edge to edge: strokes kept on the piece
## (never on the mat beside it) clean it, the brush is wide, and Turn works.
func _barley_cleaning(device: Dictionary, steps: Array) -> void:
	var s = RepairSession.new(device, steps)
	var guard := 0
	while str(s.current_step()) != "clean" and not s.is_complete() and guard < 80:
		guard += 1
		RepairBoard.apply_hint(s)
	_expect(str(s.current_step()) == "clean", "barley reaches the cleaning close-up")
	var stage = CleanStage.new()
	_expect(CleanStage.BRUSH_PX >= 96.0, "the cleaning brush is at least a fingertip and a half wide")
	_expect(Reach.big_enough(CleanStage.TURN_BUTTON, 72), "the Turn button is at least 72 px")
	var count := 0
	while str(s.current_step()) == "clean" and count < 8:
		count += 1
		stage.prepare(s)
		stage._enter_closeup(s)
		stage.slide = 1.0
		var id := str(stage.shown_id)
		s.pick_tool(s.clean_tool(id))
		var rect: Rect2 = stage.visual_rect(s)
		var tex := BarleyArt.texture(str(BarleyArt.FILES[id][0]))
		var aspect := float(tex.get_width()) / float(tex.get_height())
		_expect(absf(rect.size.x / rect.size.y - aspect) < 0.02, "barley %s is shown at its painting's shape" % id)
		# Turned a quarter, then scrubbed only inside the turned piece.
		stage.pointer_down(s, CleanStage.TURN_BUTTON.get_center())
		_expect(stage.turns == 1, "Turn gives barley %s a quarter turn" % id)
		stage.pointer_move(s, rect.get_center())
		_expect(stage.coverage == 0.0, "a finger that pressed Turn does not wipe barley %s" % id)
		stage.tick(1.0, s)
		_expect(absf(stage.spin - PI * 0.5) < 0.001, "barley %s ends upright on its side" % id)
		var half: Vector2 = stage._turned_half(rect.size)
		var box := Rect2(rect.get_center() - half, half * 2.0).grow(-12)
		var first := true
		var rows := maxi(3, int(ceil(box.size.y / (CleanStage.BRUSH_PX * 0.6))) + 1)
		for row in rows:
			var y := lerpf(box.position.y, box.end.y, float(row) / float(rows - 1))
			var xs := [box.position.x, box.end.x] if row % 2 == 0 else [box.end.x, box.position.x]
			for k in 9:
				var point := Vector2(lerpf(xs[0], xs[1], float(k) / 8.0), y)
				if first:
					stage.pointer_down(s, point)
					first = false
				else:
					stage.pointer_move(s, point)
		_expect(bool(s.grime_done.get(id, false)), "barley %s comes clean from strokes on the piece alone (%d%%)" % [id, int(stage.coverage * 100.0)])
		stage.phase = "idle"


## Pieces come off in any order that makes sense, and go back the same way:
## only what sits on top of a piece has to be off (or back) first.
func _barley_free_order(device: Dictionary, steps: Array) -> void:
	var s = RepairSession.new(device, steps)
	var layout := DataBank.load_layout()
	_expect(MatParts.free_order(device), "the barley brick's pieces say what sits on them")
	var guard := 0
	while str(s.current_step()) != "open_shell" and guard < 40:
		guard += 1
		RepairBoard.apply_hint(s)
	s.pick_tool("pry")
	_expect(not s.lift_panel("batteries"), "the cells stay in until the battery door is off")
	_expect(not s.lift_panel("back_cover"), "the back shell stays on while the card and cells are in it")
	_expect(s.lift_panel("battery_door"), "the battery door can come off before the story card")
	_expect(s.lift_panel("batteries"), "then the cells")
	_expect(not s.lift_panel("back_cover"), "the back shell still waits for the story card")
	_expect(s.lift_panel("cartridge") and s.lift_panel("back_cover"), "card, then back shell")
	_expect(not s.lift_panel("screen") and not s.lift_panel("button_coral"), "the face parts wait under the board")
	_expect(s.lift_panel("board"), "the board comes out once the back shell is off")
	var targets: Array = RepairBoard.targets_for(device, layout, s)
	_expect(targets.size() == 4, "with the board out, all four face parts can be touched (%d)" % targets.size())
	for i in targets.size():
		var t: Dictionary = targets[i]
		var pid := str(t["id"]).trim_prefix("lift_")
		_expect(Rect2(t["rect"]).has_point(BarleyArt.piece_home(pid)), "barley %s is touched on itself" % pid)
		_expect(Reach.hit_id(BarleyArt.piece_home(pid), targets) == str(t["id"]), "touching barley %s picks that piece, not its neighbour" % pid)
		for j in range(i + 1, targets.size()):
			_expect(Reach.overlap_area(t["rect"], targets[j]["rect"]) <= 1.0, "barley %s and %s touch areas don't overlap" % [pid, targets[j]["id"]])
	_expect(s.lift_panel("button_mustard") and s.lift_panel("dpad") and s.lift_panel("button_coral") and s.lift_panel("screen"), "the face parts come off in any order")
	_expect(s.shell_open, "with every piece off, the console is open")
	while str(s.current_step()) != "close_shell" and not s.is_complete() and guard < 120:
		guard += 1
		RepairBoard.apply_hint(s)
	_expect(not s.return_panel("board"), "the board waits for the face parts to be back")
	_expect(not s.return_panel("cartridge"), "the story card waits for the back shell")
	_expect(s.return_panel("dpad") and s.return_panel("screen"), "face parts go back in any order")
	_expect(not s.return_panel("board"), "the board still waits for both buttons")
	_expect(s.return_panel("button_coral") and s.return_panel("button_mustard") and s.return_panel("board"), "then the board")
	_expect(s.return_panel("back_cover"), "then the back shell")
	_expect(not s.return_panel("battery_door"), "the battery door waits for the cells")
	_expect(s.return_panel("cartridge") and s.return_panel("batteries") and s.return_panel("battery_door"), "card, cells and door go back in any order that fits")
	_expect(s.shell_closed, "with every piece back, the console is closed")
	# The validator catches pieces that wait on each other or on a piece that isn't there.
	var looped: Dictionary = device.duplicate(true)
	for part in looped["mat_parts"]:
		if str(part.get("id", "")) == "board":
			part["after"] = ["screen"]
	_expect(not RepairBoard.validate(looped, layout).is_empty(), "the validator rejects pieces that wait on each other")
	var ghost: Dictionary = device.duplicate(true)
	ghost["mat_parts"][0]["after"] = ["lid"]
	_expect(not RepairBoard.validate(ghost, layout).is_empty(), "the validator rejects waiting on a piece that isn't there")
