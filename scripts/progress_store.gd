extends Node

const DEFAULT_PATH := "user://cozy_bench_progress.json"

var path := DEFAULT_PATH
var completed := {}
var muted := false
var shake := true


func _ready() -> void:
	load_data()


func load_data() -> void:
	completed = {}
	muted = false
	shake = true
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data == null or not (data is Dictionary):
		return
	for id in data.get("completed", []):
		completed[str(id)] = true
	muted = bool(data.get("muted", false))
	shake = bool(data.get("shake", true))


func save_data() -> void:
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file == null:
		push_error("Could not save progress: %s" % error_string(FileAccess.get_open_error()))
		return
	var payload := {
		"completed": completed.keys(),
		"muted": muted,
		"shake": shake,
	}
	file.store_string(JSON.stringify(payload))


func is_complete(id: String) -> bool:
	return bool(completed.get(id, false))


func mark_complete(id: String) -> void:
	completed[id] = true
	save_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_data()
