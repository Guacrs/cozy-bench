extends Node

const DEFAULT_PATH := "user://cozy_bench_progress.json"

var path := DEFAULT_PATH
var completed := {}
var best_stars := {}
var muted := false
var shake := true
var intro_seen := false


func _ready() -> void:
	load_data()


func load_data() -> void:
	completed = {}
	best_stars = {}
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
	var saved_stars = data.get("stars", {})
	if saved_stars is Dictionary:
		for id in saved_stars.keys():
			best_stars[str(id)] = clampi(int(saved_stars[id]), 0, 3)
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
		"stars": best_stars,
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


## Records a finished repair. Stars only ever go up, so replaying is never a loss.
func mark_complete(id: String, stars: int = 0) -> void:
	completed[id] = true
	best_stars[id] = maxi(int(best_stars.get(id, 0)), clampi(stars, 0, 3))
	save_data()


func stars_for(id: String) -> int:
	return int(best_stars.get(id, 0))


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_data()
