extends Node

const DEFAULT_PATH := "user://cozy_bench_progress.json"

var path := DEFAULT_PATH
var completed := {}
var muted := false
var shake := true
var intro_seen := false


func _ready() -> void:
	load_data()


func load_data() -> void:
	completed = {}
	muted = false
	shake = true
	intro_seen = false
	if not FileAccess.file_exists(path):
		return
	var data = JSON.parse_string(FileAccess.get_file_as_string(path))
	if data == null or not (data is Dictionary):
		return
	for id in data.get("completed", []):
		completed[str(id)] = true
	muted = bool(data.get("muted", false))
	shake = bool(data.get("shake", true))
	intro_seen = bool(data.get("intro_seen", false))


## Writes to a temporary file first and then swaps it in, so a crash or a
## killed app mid-save can never leave a half-written save behind.
func save_data() -> void:
	var temp_path := path + ".tmp"
	var file := FileAccess.open(temp_path, FileAccess.WRITE)
	if file == null:
		push_error("Could not save progress: %s" % error_string(FileAccess.get_open_error()))
		return
	var payload := {
		"completed": completed.keys(),
		"muted": muted,
		"shake": shake,
		"intro_seen": intro_seen,
	}
	file.store_string(JSON.stringify(payload))
	file.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(temp_path), ProjectSettings.globalize_path(path))
	if err != OK:
		push_error("Could not save progress: %s" % error_string(err))


func is_complete(id: String) -> bool:
	return bool(completed.get(id, false))


func mark_complete(id: String) -> void:
	completed[id] = true
	save_data()


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_data()
