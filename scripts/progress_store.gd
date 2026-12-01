extends Node

const Workshop = preload("res://scripts/workshop.gd")
const DEFAULT_PATH := "user://cozy_bench_progress.json"

var path := DEFAULT_PATH
var completed := {}
var best_stars := {}
var muted := false
var shake := true
var intro_seen := false
var coins := 0
## Bought tools and decorations, by shop id.
var owned := {}
## Which owned decoration sits on each bench spot.
var decor := {}
## How each gadget was polished after its repair: paint color and stickers.
var looks := {}


func _ready() -> void:
	load_data()


func load_data() -> void:
	completed = {}
	best_stars = {}
	muted = false
	shake = true
	intro_seen = false
	coins = 0
	owned = {}
	decor = {}
	looks = {}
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
	coins = maxi(0, int(data.get("coins", 0)))
	for id in data.get("owned", []):
		owned[str(id)] = true
	var saved_decor = data.get("decor", {})
	if saved_decor is Dictionary:
		for spot in saved_decor.keys():
			if owned.has(str(saved_decor[spot])):
				decor[str(spot)] = str(saved_decor[spot])
	var saved_looks = data.get("looks", {})
	if saved_looks is Dictionary:
		looks = saved_looks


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
		"coins": coins,
		"owned": owned.keys(),
		"decor": decor,
		"looks": looks,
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


## Marks a repair done, pays its coins and saves once. Returns the coins earned.
func finish_repair(id: String, stars: int, shop: Dictionary) -> int:
	var first := not is_complete(id)
	var earned := Workshop.coins_for(shop, first, stars, stars_for(id))
	coins += earned
	mark_complete(id, stars)
	return earned


func stars_for(id: String) -> int:
	return int(best_stars.get(id, 0))


func has_tool(tool: String) -> bool:
	return Workshop.has_tool(tool, owned)


func owns(id: String) -> bool:
	return bool(owned.get(id, false))


## Buys a tool or decoration with coins. Returns false, and changes nothing,
## if it is already owned or there are not enough coins.
func buy(entry: Dictionary) -> bool:
	var id := str(entry.get("id", ""))
	var price := int(entry.get("price", 0))
	if id.is_empty() or owns(id) or price <= 0 or coins < price:
		return false
	coins -= price
	owned[id] = true
	if entry.has("spot"):
		decor[str(entry["spot"])] = id
	save_data()
	return true


## Puts an owned decoration on its spot, or takes it off if it is already there.
func toggle_decor(entry: Dictionary) -> void:
	var id := str(entry.get("id", ""))
	var spot := str(entry.get("spot", ""))
	if not owns(id) or spot.is_empty():
		return
	if decor.get(spot, "") == id:
		decor.erase(spot)
	else:
		decor[spot] = id
	save_data()


## Polish choices for one gadget: {"paint": "hex", "stickers": [...]}.
func save_look(id: String, look: Dictionary) -> void:
	looks[id] = look
	save_data()


func look_for(id: String) -> Dictionary:
	var look = looks.get(id, {})
	return look if look is Dictionary else {}


## For tests and the touch playthrough: every tool on the rack.
func grant_all_tools() -> void:
	for entry in Workshop.load_shop().get("tools", []):
		owned[str(entry.get("id", ""))] = true


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_data()
