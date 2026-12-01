extends RefCounted

## Loads the shared action set, bench layout, and device files.


static func read_json(path: String) -> Variant:
	var text := FileAccess.get_file_as_string(path)
	if text.is_empty() and not FileAccess.file_exists(path):
		push_error("Missing data file: %s" % path)
		return null
	return JSON.parse_string(text)


static func load_action_steps() -> Array:
	var data = read_json("res://data/action_set.json")
	if data == null or not (data is Dictionary):
		return []
	return data.get("steps", [])


static func load_action_set() -> Dictionary:
	var data = read_json("res://data/action_set.json")
	return data if data is Dictionary else {}


static func load_layout() -> Dictionary:
	var data = read_json("res://data/layout.json")
	if data == null or not (data is Dictionary):
		return {}
	return data


static func load_devices() -> Array:
	var out: Array = []
	var dir := DirAccess.open("res://data/devices")
	if dir == null:
		push_error("Cannot open res://data/devices")
		return out
	var names: Array = []
	dir.list_dir_begin()
	var file_name := dir.get_next()
	while file_name != "":
		if not dir.current_is_dir() and file_name.ends_with(".json"):
			names.append(file_name)
		file_name = dir.get_next()
	dir.list_dir_end()
	names.sort()
	for json_name in names:
		var device = read_json("res://data/devices/%s" % json_name)
		if device is Dictionary:
			out.append(device)
	out.sort_custom(func(a, b): return int(a.get("order", 0)) < int(b.get("order", 0)))
	return out
